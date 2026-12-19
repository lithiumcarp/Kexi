import 'package:flutter/material.dart';

import 'dart:async';

import 'local_preferences.dart';
import 'p2_device_visual.dart';

class P2DeviceVisualCard extends StatefulWidget {
  const P2DeviceVisualCard({
    super.key,
    required this.preferences,
    required this.onSelect,
    this.onDetected,
  });
  final LocalPreferences preferences;
  final ValueChanged<VisualPreset> onSelect;
  final ValueChanged<DeviceVisualAdvice>? onDetected;
  @override
  State<P2DeviceVisualCard> createState() => _DeviceVisualCardState();
}

class _DeviceVisualCardState extends State<P2DeviceVisualCard> {
  DeviceVisualResult? _result;
  Timer? _deadline;
  bool _expired = false;
  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    _deadline = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      _expired = true;
      setState(() => _result = const DeviceVisualResult('', null));
    });
    final result = await readDeviceVisualAdvice();
    _deadline?.cancel();
    if (!mounted || _expired) return;
    setState(() => _result = result);
    if (result.advice != null) widget.onDetected?.call(result.advice!);
  }

  @override
  void dispose() {
    _deadline?.cancel();
    super.dispose();
  }

  bool _selected(VisualPreset p) {
    final preferences = widget.preferences;
    if (!preferences.frostedGlass) return p == VisualPreset.minimal;
    if (!preferences.liquidGlass &&
        preferences.gaussianQuality == GaussianQuality.standard) {
      return p == VisualPreset.light;
    }
    if (preferences.liquidGlass) {
      return p ==
          (preferences.gaussianQuality == GaussianQuality.high
              ? VisualPreset.refined
              : VisualPreset.balanced);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final advice = _result?.advice;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        key: const Key('device-visual-advice'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: colors.primary.withValues(alpha: .16)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.primary.withValues(alpha: .10),
              colors.surface.withValues(alpha: .85),
              colors.tertiary.withValues(alpha: .07),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  color: colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '设备推荐',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _result == null
                  ? '正在读取本机芯片…'
                  : advice != null
                  ? '${advice.name} · 建议${advice.profile.label}'
                  : !_result!.readOk
                  ? '系统未提供芯片信息 · 可手动选择'
                  : _result!.chip.isEmpty
                  ? '${_result!.marketName.isEmpty ? '本机' : _result!.marketName} · 系统未报告芯片型号 · 可手动选择'
                  : '已识别 ${_result!.marketName.isEmpty ? '' : '${_result!.marketName} · '}${_result!.chip.toUpperCase()} · 暂未收录，可手动选择',
              style: TextStyle(
                color: colors.primary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final p in VisualPreset.values)
                  ChoiceChip(
                    key: Key('visual-preset-${p.name}'),
                    selected: _selected(p),
                    label: Text(p.label),
                    onSelected: (_) => widget.onSelect(p),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
