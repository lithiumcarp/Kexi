import 'package:flutter/material.dart';

import '../p2_palette.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_store.dart';
import '../p4_island_setup.dart';

/// R12 first-run permission guide: four short steps with icons, each one
/// tap. Nothing is required; "稍后" is always available and the same items
/// live in 设置 › 系统权限.
class R12PermissionGuide extends StatefulWidget {
  const R12PermissionGuide({super.key, required this.store});
  final P2Store store;

  static bool shouldShow(P2Store store) =>
      !store.preferences.permissionGuideSeen &&
      store.reminderStatus?.supported == true;

  @override
  State<R12PermissionGuide> createState() => _R12PermissionGuideState();
}

class _R12PermissionGuideState extends State<R12PermissionGuide>
    with WidgetsBindingObserver {
  bool _busy = false;
  final _visited = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from a system settings page: re-read what changed.
    if (state == AppLifecycleState.resumed) widget.store.refreshReminders();
  }

  Future<void> _do(String key, Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
      _visited.add(key);
      await widget.store.refreshReminders();
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    try {
      await widget.store.savePreferences(
        widget.store.preferences.copyWith(
          permissionGuideSeen: true,
          reminderPrompted: true,
        ),
      );
    } catch (_) {}
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final palette = P2Palette.of(context);
      final s = widget.store.reminderStatus;
      final reminders = widget.store.reminders;
      final xiaomi = (s?.manufacturer ?? '').toLowerCase().contains(
        RegExp('xiaomi|redmi|poco'),
      );
      final steps = <_Step>[
        _Step(
          'notify',
          Icons.notifications_active_outlined,
          '通知',
          '课前提醒、下课提示',
          s?.notificationsAllowed == true,
          () => _do('notify', () async {
            final ok = await reminders.requestPermission();
            if (!ok) await reminders.openSettings('notificationSettings');
          }),
        ),
        _Step(
          'exact',
          Icons.alarm_on_outlined,
          '精确闹钟',
          '提醒准时，不被系统推迟',
          s?.exact == true,
          () => _do('exact', () => reminders.openSettings('exactSettings')),
        ),
        _Step(
          'battery',
          Icons.battery_saver_outlined,
          xiaomi ? '自启动与省电策略' : '后台与省电',
          xiaomi ? '设为“无限制”并允许自启动' : '允许后台运行，避免提醒被清理',
          s != null && !s.batteryOptimized,
          () => _do('battery', () async {
            if (xiaomi) await reminders.openSettings('autostartSettings');
            await reminders.openSettings('batterySettings');
          }),
        ),
        if (xiaomi)
          _Step(
            'island',
            Icons.blur_circular_rounded,
            '超级岛（可选）',
            '上课倒计时显示在状态栏',
            s?.liveFocusAllowed == true || s?.localIslandEnabled == true,
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    P4IslandSetupPage(reminders: reminders, initialStatus: s),
              ),
            ),
          ),
      ];
      final done = steps.where((e) => e.done).length;
      return PopScope(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop && !widget.store.preferences.permissionGuideSeen) {
            widget.store
                .savePreferences(
                  widget.store.preferences.copyWith(permissionGuideSeen: true),
                )
                .ignore();
          }
        },
        child: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.6, end: 1),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.elasticOut,
                    builder: (context, v, child) => Transform.scale(
                      scale: v,
                      alignment: Alignment.centerLeft,
                      child: child,
                    ),
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: palette.navSelected.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.verified_user_rounded,
                        color: palette.navSelected,
                        size: 30,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '让提醒准时到达',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '安卓会限制后台应用。下面几项打开后，课前提醒才可靠。都可以稍后在 设置 › 系统权限 里改。',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: palette.muted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  for (var i = 0; i < steps.length; i++)
                    _StepTile(step: steps[i], index: i, busy: _busy),
                  const Spacer(),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        end: steps.isEmpty ? 1 : done / steps.length,
                      ),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) =>
                          LinearProgressIndicator(value: v, minHeight: 4),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('permission-guide-done'),
                    onPressed: _finish,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(done == steps.length ? '完成' : '稍后再说'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Step {
  const _Step(
    this.key,
    this.icon,
    this.title,
    this.note,
    this.done,
    this.onTap,
  );
  final String key, title, note;
  final IconData icon;
  final bool done;
  final VoidCallback onTap;
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.step,
    required this.index,
    required this.busy,
  });
  final _Step step;
  final int index;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 18),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: busy || step.done ? null : step.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    step.icon,
                    color: step.done ? palette.navSelected : palette.ink,
                    size: 26,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step.title,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          step.note,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: step.done
                        ? Icon(
                            Icons.check_circle_rounded,
                            key: const ValueKey('ok'),
                            color: palette.navSelected,
                          )
                        : Text(
                            '去开启',
                            key: const ValueKey('go'),
                            style: TextStyle(
                              color: palette.navSelected,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
