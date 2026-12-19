import 'dart:async';

import 'package:flutter/material.dart';

import 'local_reminders.dart';
import 'p2_palette.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_store.dart';
import 'p2_visual.dart';

class P4ReminderCheckPage extends StatefulWidget {
  const P4ReminderCheckPage({super.key, required this.store});
  final P2Store store;
  @override
  State<P4ReminderCheckPage> createState() => _ReminderCheckState();
}

class _ReminderCheckState extends State<P4ReminderCheckPage>
    with WidgetsBindingObserver {
  bool _busy = false;
  P2Store get store => widget.store;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(store.refreshReminders());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) unawaited(store.refreshReminders());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _action(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showP2Error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settings(String target) =>
      _action(() => store.reminders.openSettings(target));
  Future<void> _finish() => _action(() async {
    await store.reminders.acknowledgeCheck();
    await store.refreshReminders();
    if (mounted) Navigator.pop(context);
  });
  Widget _item(String title, String detail, List<(String, String)> actions) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: P2FormSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: P2Palette.of(context).muted,
                ),
              ),
              if (actions.isNotEmpty)
                Wrap(
                  spacing: 10,
                  children: [
                    for (final action in actions)
                      TextButton(
                        onPressed: _busy ? null : () => _settings(action.$2),
                        child: Text(action.$1),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final s = store.reminderStatus;
      final importance = s == null
          ? 0
          : (store.preferences.remindBefore ? s.channelImportance('before') : 4)
                .clamp(0, 4);
      final ending = store.preferences.remindEnding
          ? (s?.channelImportance('ending') ?? 0)
          : 4;
      final brand = s?.manufacturer ?? '';
      final background = brand.contains('xiaomi') || brand.contains('redmi')
          ? '可在应用信息的省电策略中选择无限制，并在后台自启动管理中允许本应用。'
          : brand.contains('oppo') ||
                brand.contains('oneplus') ||
                brand.contains('realme')
          ? '可在应用信息的耗电管理中允许后台活动，并检查自启动设置。'
          : '可在应用信息的电池设置中放宽后台限制；若系统提供自启动选项，可允许本应用。';
      return P2BrandedScaffold(
        title: '提醒检查',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            32,
          ),
          children: [
            const P2PageIntro(
              eyebrow: 'REMINDER CHECK',
              title: '让提醒，准时被看见',
              description: '准时触发、通知展示和实时卡片由不同设置控制，逐项确认即可。',
            ),
            const SizedBox(height: 20),
            if (s == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              if (!s.sourceValid || store.reminderError != null)
                _item(
                  '提醒计划需要同步',
                  store.reminderError?.toString() ??
                      '课表与提醒计划尚未一致，请返回课程提醒页重新同步。',
                  const [],
                ),
              _item(
                '系统通知',
                s.notificationsAllowed ? '已允许发送通知。' : '尚未允许，课程提醒无法出现在通知栏。',
                const [('管理通知', 'notificationSettings')],
              ),
              _item(
                '准时提醒',
                s.exact ? '已允许精确提醒。' : '尚未允许精确提醒，系统可能推迟触发，超过有效时间的课程提醒将跳过。',
                const [('管理准时提醒', 'exactSettings')],
              ),
              _item(
                '横幅与锁屏',
                importance >= 4 && ending >= 4
                    ? '通知类别已具备标准弹出条件；厂商横幅开关和锁屏显示仍需实际确认。'
                    : '部分课程通知类别未达到弹出重要级别。请在对应设置中选择允许提醒，并检查横幅、声音与锁屏显示。',
                [
                  if (store.preferences.remindBefore)
                    ('课前提醒设置', 'beforeChannelSettings'),
                  if (store.preferences.remindEnding)
                    ('下课提醒设置', 'endingChannelSettings'),
                ],
              ),
              _item(
                '后台运行 · 需手动确认',
                '${s.powerSave
                    ? '当前已开启省电模式。'
                    : s.batteryOptimized
                    ? '系统电池优化已开启。'
                    : '系统电池优化未限制本应用。'}$background 不同系统名称可能不同，应用不能可靠读取厂商自启动开关。',
                const [('查看后台设置', 'batterySettings')],
              ),
              _item(
                '课程实时卡片',
                store.preferences.liveActivities
                    ? s.liveDetail
                    : '当前未开启实时卡片，普通课程通知仍可使用。',
                store.preferences.liveActivities
                    ? const [('系统实时通知设置', 'liveSettings')]
                    : const [],
              ),
              if (s.doNotDisturb)
                _item('当前已开启勿扰', '横幅、声音可能受勿扰规则影响，请按自己的需要检查系统设置。', const []),
              const Text(
                '完成后可在课程提醒页进行立即测试或一分钟后后台测试。强行停止应用后需再次打开恢复提醒。',
                style: TextStyle(fontSize: 12, height: 1.6),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('reminder-check-done'),
                onPressed: _busy ? null : _finish,
                child: const Text('完成检查'),
              ),
              TextButton(
                onPressed: _busy ? null : _finish,
                child: const Text('稍后再调整'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class P4ReminderCheckBanner extends StatelessWidget {
  const P4ReminderCheckBanner({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: P2FormSection(
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.notifications_active_outlined,
            color: P2Palette.of(context).primary,
          ),
          title: const Text('检查一下课程提醒'),
          subtitle: const Text('确认准时提醒、横幅与后台设置'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onOpen,
        ),
      ),
    ),
  );
}

class P4ReminderDiagnosticsPage extends StatefulWidget {
  const P4ReminderDiagnosticsPage({super.key, required this.reminders});
  final LocalReminders reminders;
  @override
  State<P4ReminderDiagnosticsPage> createState() => _ReminderDiagnosticsState();
}

class _ReminderDiagnosticsState extends State<P4ReminderDiagnosticsPage> {
  late Future<List<Map<String, dynamic>>> _rows = widget.reminders
      .diagnostics();
  String _time(Object? value) {
    if (value is! num) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(value.toInt());
    return '${d.month}/${d.day} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}';
  }

  static const labels = {
    'scheduled': '提醒时间点已登记',
    'triggered': '系统已唤醒提醒处理',
    'posted': '课程通知已提交系统',
    'post_failed': '通知提交失败',
    'expired': '提醒已过期',
    'source_blocked': '课表校验未通过',
    'schedule_failed': '时间点登记失败',
    'test_scheduled': '后台测试已登记',
    'test_triggered': '后台测试已触发',
    'test_posted': '测试通知已提交系统',
    'test_expired': '后台测试已过期',
    'test_blocked': '后台测试被阻止',
    'test_failed': '后台测试失败',
  };
  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '提醒诊断',
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 32),
      children: [
        const P2PageIntro(
          eyebrow: 'LOCAL DIAGNOSTICS',
          title: '提醒诊断',
          description: '最近50条本机处理记录。“已提交系统”不代表用户一定看到了横幅。',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                setState(() => _rows = widget.reminders.diagnostics()),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('刷新记录'),
          ),
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _rows,
          builder: (context, s) {
            if (s.hasError) return const Text('暂时无法读取记录，请重试。');
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.data!.isEmpty) return const Text('还没有提醒处理记录。');
            return Column(
              children: [
                for (final row in s.data!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: P2FormSection(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            labels[row['result']] ?? '提醒处理记录',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '处理 · ${_time(row['at'])}${row['planned'] == null ? '' : '\n计划 · ${_time(row['planned'])}'}',
                            style: const TextStyle(fontSize: 12, height: 1.6),
                          ),
                          if (row['detail'] is String &&
                              (row['detail'] as String).isNotEmpty)
                            Text(
                              row['detail'] as String,
                              style: const TextStyle(fontSize: 12, height: 1.6),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
