import 'dart:async';

import 'package:flutter/material.dart';

import 'r12/step_flow.dart';

import 'local_reminders.dart';
import 'p2_palette.dart';
import 'p2_motion.dart';
import 'p2_visual.dart';

Future<bool> confirmIslandMode(BuildContext context) async =>
    await showP2Dialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('开启超级岛实验模式？'),
        content: const Text(
          '发送课程卡片时，课汐会通过你授权的 Shizuku 让小米服务框架断网约 0.2 秒，然后恢复并核对。如果系统的这条规则链原本是关着的，会临时打开，用完再关回原样。这段时间里系统推送可能短暂延迟。\n\n'
          '请保持 Shizuku 运行。异常时可在此恢复；若恢复未确认，请停止使用实验模式，必要时重启手机后检查。\n\n'
          '系统不放行时，自动改发普通课程通知，开关保持开启。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('暂不开启'),
          ),
          FilledButton(
            key: const Key('local-island-confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('了解并开启'),
          ),
        ],
      ),
    ) ??
    false;

class P4IslandSetupPage extends StatefulWidget {
  const P4IslandSetupPage({
    super.key,
    required this.reminders,
    this.initialStatus,
  });
  final LocalReminders reminders;
  final ReminderStatus? initialStatus;
  @override
  State<P4IslandSetupPage> createState() => _P4IslandSetupPageState();
}

class _P4IslandSetupPageState extends State<P4IslandSetupPage>
    with WidgetsBindingObserver {
  ReminderStatus? _status;
  bool _busy = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      final value = await widget.reminders.status();
      if (mounted) setState(() => _status = value);
    } catch (_) {
      if (mounted) setState(() => _message = '未能读取状态，请稍后重新检查。');
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await work();
      await _refresh();
    } catch (_) {
      if (mounted) setState(() => _message = '操作未完成，请按下方指引手动进入，或重新检查状态。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String target) =>
      _run(() => widget.reminders.openSettings(target));
  Widget _button(
    String id,
    String text,
    VoidCallback? onTap, {
    IconData icon = Icons.arrow_outward_rounded,
  }) => OutlinedButton.icon(
    key: Key(id),
    onPressed: _busy ? null : onTap,
    icon: Icon(icon, size: 18),
    label: Text(text),
  );
  static const _hints = {
    0: '超级岛是课程通知的一种样式',
    1: '免 Root 授权工具，约 3 MB',
    2: '用无线调试启动，一次配对长期可用',
    3: '在 Shizuku 弹窗里点允许',
    4: '打开开关即可，测试可选',
  };
  static const _icons = {
    0: Icons.notifications_active_outlined,
    1: Icons.download_rounded,
    2: Icons.play_circle_outline_rounded,
    3: Icons.verified_user_outlined,
    4: Icons.blur_circular_rounded,
  };
  R12FlowStep _step(
    int number,
    String title,
    bool complete,
    List<Widget> content,
  ) => R12FlowStep(
    title: title,
    done: complete,
    hint: _hints[number],
    icon: _icons[number],
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: content,
    ),
  );

  Widget _body(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: const TextStyle(fontSize: 13, height: 1.6)),
  );
  @override
  Widget build(BuildContext context) {
    final s = _status;
    final installed = s?.shizukuInstalled == true,
        running = s?.shizukuRunning == true,
        authorized = s?.shizukuAuthorized == true;
    final state = s?.localIslandRecoveryPending == true
        ? '需要恢复'
        : !installed
        ? '等待安装'
        : !running
        ? '等待启动'
        : !authorized
        ? '等待授权'
        : s?.localIslandSupported == true
        ? '可以开启'
        : '本机暂不可用';
    return P2BrandedScaffold(
      title: '超级岛实验模式',
      onBack: () => Navigator.maybePop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          const P2PageIntro(title: '超级岛实验模式'),
          const SizedBox(height: 20),
          P2FormSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s == null ? '正在检查' : state,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: P2Palette.of(context).primary,
                  ),
                ),
                const SizedBox(height: 8),
                _body(s?.localIslandDetail ?? '读取系统与授权状态…'),
                if (s?.localIslandError != null) _body(s!.localIslandError!),
                if (_message != null) _body(_message!),
                _button(
                  'island-guide-refresh',
                  _busy ? '正在处理…' : '重新检查',
                  () => _run(() async {}),
                  icon: Icons.refresh_rounded,
                ),
                if (s?.localIslandRecoveryPending == true)
                  _button(
                    'island-guide-restore',
                    '恢复小米服务联网',
                    () => _run(() async {
                      await widget.reminders.restoreLocalIsland();
                    }),
                    icon: Icons.restore_rounded,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          R12StepFlow(
            doneMessage: '超级岛已开启',
            steps: [
              if (s?.notificationsAllowed != true)
                _step(0, '允许课汐发通知', false, [
                  _body('超级岛是课程通知的一种显示方式，需要先允许通知。'),
                  _button(
                    'island-guide-notify',
                    '允许通知',
                    () => _run(() async {
                      await widget.reminders.requestPermission();
                    }),
                    icon: Icons.notifications_active_outlined,
                  ),
                ]),
              _step(1, '安装 Shizuku', installed, [
                _body(
                  installed ? '已安装官方工具。' : 'Shizuku 为实验模式提供授权能力，可免 Root 使用。',
                ),
                _button(
                  'island-guide-download',
                  '官方下载',
                  () => _open('shizukuDownload'),
                ),
              ]),
              _step(2, '启动 Shizuku', running, [
                _body(
                  running
                      ? 'Shizuku 正在运行。'
                      : '在 Shizuku 中按“通过无线调试启动”完成配对并启动，再返回课汐。',
                ),
                _button(
                  'island-guide-open',
                  '打开 Shizuku',
                  installed ? () => _open('openShizuku') : null,
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  expansionAnimationStyle:
                      MediaQuery.disableAnimationsOf(context)
                      ? AnimationStyle.noAnimation
                      : null,
                  title: const Text('首次启动步骤', style: TextStyle(fontSize: 14)),
                  children: [
                    _body(
                      '1. 在手机“关于手机”中启用开发者选项。\n2. 在开发者选项中开启无线调试。\n3. 回到 Shizuku 选择配对，按其提示填写配对码，然后启动。\n4. 回到课汐，点击“授权课汐”。\n\n部分小米系统还需开启“USB 调试（安全设置）”。配对码仅在 Shizuku 中输入。手机重启后通常需重新启动 Shizuku。',
                    ),
                    _button(
                      'island-guide-developer',
                      '打开开发者选项',
                      () => _open('shizukuDeveloperSettings'),
                    ),
                    _button(
                      'island-guide-official',
                      '官方图文指引',
                      () => _open('shizukuGuide'),
                    ),
                  ],
                ),
              ]),
              _step(3, '授权课汐', authorized, [
                _body(
                  authorized
                      ? '已授权'
                      : '点击下方按钮，在 Shizuku 的授权窗口中允许课汐。只有你点击时才发起授权。',
                ),
                _button(
                  'island-guide-authorize',
                  authorized ? '授权已就绪' : '允许课汐使用 Shizuku',
                  running && !authorized
                      ? () => _run(() async {
                          final allowed = await widget.reminders
                              .requestIslandPermission();
                          if (!allowed && mounted) {
                            setState(
                              () => _message =
                                  '尚未获得授权。可在 Shizuku 的应用管理中允许课汐，然后返回重新检查。',
                            );
                          }
                        })
                      : null,
                  icon: Icons.verified_user_outlined,
                ),
              ]),
              _step(4, '开启并测试', s?.localIslandEnabled == true, [
                SwitchListTile.adaptive(
                  key: const Key('island-guide-enabled'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('超级岛实验模式'),
                  value: s?.localIslandEnabled == true,
                  // Never a silent grey switch: when it cannot turn on, a tap
                  // explains the one blocking reason instead of doing nothing.
                  subtitle:
                      s?.localIslandEnabled == true ||
                          (s?.localIslandSupported == true &&
                              s?.localIslandRecoveryPending != true)
                      ? null
                      : Text(
                          '暂不能开启：${s?.localIslandDetail ?? '正在检查'}',
                          key: const Key('island-guide-blocker'),
                          style: const TextStyle(fontSize: 12.5, height: 1.5),
                        ),
                  onChanged: _busy
                      ? null
                      : (value) {
                          final allowed =
                              s?.localIslandEnabled == true ||
                              (s?.localIslandSupported == true &&
                                  s?.localIslandRecoveryPending != true);
                          if (!allowed) {
                            setState(
                              () => _message =
                                  '还不能开启：${s?.localIslandDetail ?? '正在检查本机状态'}。按上面的步骤完成后点“重新检查”。',
                            );
                            return;
                          }
                          _run(() async {
                            if (value && !await confirmIslandMode(context)) {
                              return;
                            }
                            await widget.reminders.setLocalIsland(value);
                          });
                        },
                ),
                if (s?.localIslandLastAttempt != null)
                  _body('最近一次：${s!.localIslandLastAttempt}'),
                _body('可选：发一条测试提醒，看看顶部是否出现超级岛。'),
                _button(
                  'island-guide-test',
                  '发一条测试提醒',
                  s?.localIslandEnabled == true &&
                          s?.notificationsAllowed == true
                      ? () => _run(() async {
                          final sent = await widget.reminders.testLive();
                          if (mounted) {
                            setState(
                              () => _message = sent
                                  ? '已发送，看看手机顶部和通知栏。'
                                  : '没发出去，请检查课汐的通知权限。',
                            );
                          }
                        })
                      : null,
                  icon: Icons.play_arrow_rounded,
                ),
              ]),
            ],
          ),
          const SizedBox(height: 16),
          _body(
            '实验模式默认关闭，系统更新后可能需要重新检测。Shizuku 停止或接口不可用时使用普通课程通知；课程提醒仍受通知、准时提醒和后台设置影响。',
          ),
        ],
      ),
    );
  }
}
