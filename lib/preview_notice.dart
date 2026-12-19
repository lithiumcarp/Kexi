import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'p2_store.dart';

class PreviewNoticeGate extends StatefulWidget {
  const PreviewNoticeGate({
    super.key,
    required this.store,
    required this.child,
  });
  final P2Store store;
  final Widget child;
  @override
  State<PreviewNoticeGate> createState() => _PreviewNoticeGateState();
}

class _PreviewNoticeGateState extends State<PreviewNoticeGate>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final bool show = widget.store.preferences.preview215Seen < 3;
  late final int remaining = (2 - widget.store.preferences.preview215Seen)
      .clamp(0, 2);
  late final AnimationController bell = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  Timer? timer;
  int seconds = 5;
  bool accepted = false, saved = false, saving = false;
  String? error;
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (show) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!MediaQuery.disableAnimationsOf(context)) bell.repeat();
        unawaited(recordDisplay());
        timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && foreground && seconds > 0) setState(() => seconds--);
        });
      });
    }
  }

  Future<void> recordDisplay() async {
    if (saving || saved) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.store.savePreferences(
        widget.store.preferences.copyWith(preview215Seen: 3 - remaining),
      );
      if (mounted) setState(() => saved = true);
    } catch (_) {
      if (mounted) setState(() => error = '提示次数保存失败，请重试。');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    bell.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!show || accepted) return widget.child;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedBuilder(
                            animation: bell,
                            builder: (context, child) => Transform.rotate(
                              angle:
                                  math.sin(bell.value * math.pi * 6) *
                                  .13 *
                                  (1 - bell.value) *
                                  (1 - bell.value),
                              child: child,
                            ),
                            child: Icon(
                              Icons.notifications_active_rounded,
                              size: 52,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 28),
                          const Text(
                            '你正在使用的为本程序的先前预览版本',
                            style: TextStyle(
                              fontSize: 29,
                              fontWeight: FontWeight.w800,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '当前版本：微曦Glimmer Beta 2.0.0\n版本代号 Venti',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 38),
                          const Text(
                            '先前预览版本为提供给开发人员和热心用户的测试版，可能会遇到运行不稳定、功能缺失、渲染卡顿或出错、数据丢失的情况。如有遇到以上情况，敬请谅解，并请与开发组反馈相关问题。',
                            style: TextStyle(fontSize: 16, height: 1.9),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            '此提示页面还会显示 $remaining 次',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (error != null)
                            TextButton(
                              onPressed: saving ? null : recordDisplay,
                              child: Text(error!),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: saving ? null : () => SystemNavigator.pop(),
                        child: const Text('退出'),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: FilledButton(
                        key: const Key('preview-confirm'),
                        onPressed: seconds > 0 || !saved
                            ? null
                            : () {
                                timer?.cancel();
                                bell.stop();
                                setState(() => accepted = true);
                              },
                        child: Text(seconds > 0 ? '确认（$seconds 秒）' : '确认'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
