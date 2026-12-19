import 'dart:async';

import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_budget.dart';
import 'ai_controller.dart';

/// Runs only while the quota popup is open. Boundaries are recomputed from time.
class AiQuotaPanel extends StatefulWidget {
  const AiQuotaPanel({super.key, required this.ai});
  final AiController ai;
  @override
  State<AiQuotaPanel> createState() => _AiQuotaPanelState();
}

class _AiQuotaPanelState extends State<AiQuotaPanel>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _refreshing = false, _failed = false, _active = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    try {
      await widget.ai.refreshBudget();
      _failed = false;
    } catch (_) {
      _failed = true;
    } finally {
      _refreshing = false;
      if (mounted) {
        setState(() {});
        _timer?.cancel();
        if (_active && !widget.ai.usePersonal) {
          final now = widget.ai.quotaNow;
          final ms = 60000 - now.second * 1000 - now.millisecond;
          _timer = Timer(Duration(milliseconds: ms), _refresh);
        }
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (_active) unawaited(_refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.ai,
    builder: (context, _) {
      final ai = widget.ai, p = P2Palette.of(context);
      if (ai.usePersonal) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '个人 API',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: p.primary,
              ),
            ),
            const SizedBox(height: 10),
            const Text('不受共享额度限制', style: TextStyle(fontSize: 14)),
            const SizedBox(height: 16),
            Text(
              '今日请求 ${ai.requestCount} 次\n已报告 ${ai.reportedTokens} tokens',
              style: const TextStyle(height: 1.7),
            ),
            const SizedBox(height: 14),
            Text(
              '此时使用你自己的凭证，费用由你的服务商账户承担。切回内置服务后，原有共享额度继续生效。',
              style: TextStyle(fontSize: 12, height: 1.6, color: p.muted),
            ),
          ],
        );
      }
      final clock = AiQuotaClock(ai.quotaNow, effectiveDay: ai.budgetDay);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            aiPercent(ai.remaining, aiBudgetNanos),
            key: const Key('ai-daily-percent'),
            style: TextStyle(
              fontSize: 36,
              color: p.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '恢复计时 · ${clock.dailyText}',
            key: const Key('ai-daily-reset'),
            style: const TextStyle(fontSize: 13, height: 1.6),
          ),
          const SizedBox(height: 22),
          Divider(color: p.muted.withValues(alpha: .14), height: 1),
          const SizedBox(height: 18),
          const Text('本周额度', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(
            aiPercent(ai.weekRemaining, aiWeeklyBudgetNanos),
            key: const Key('ai-weekly-percent'),
            style: TextStyle(fontSize: 13, color: p.primary),
          ),
          const SizedBox(height: 8),
          Text(
            '恢复计时 · ${clock.weeklyText}',
            key: const Key('ai-weekly-reset'),
            style: const TextStyle(fontSize: 13, height: 1.6),
          ),
          if (_failed)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('额度暂未更新，请重新打开后查看。'),
            ),
        ],
      );
    },
  );
}
