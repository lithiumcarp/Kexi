import 'package:flutter/material.dart';

import 'p2_palette.dart';
import 'p2_slider.dart';
import 'p2_slider_text.dart';
import 'p2_store.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_visual.dart';

class P2PalettePage extends StatefulWidget {
  const P2PalettePage({
    super.key,
    required this.store,
    this.initialSeed,
    this.onSelected,
  });
  final P2Store store;
  final Color? initialSeed;
  final ValueChanged<Color>? onSelected;
  @override
  State<P2PalettePage> createState() => _PalettePageState();
}

class _PalettePageState extends State<P2PalettePage> {
  late Color _seed =
      widget.initialSeed ?? Color(widget.store.preferences.backgroundSeed);
  bool _saving = false;
  int _hueSettle = 0, _saturationSettle = 0;
  double get hue => HSLColor.fromColor(_seed).hue;
  double get saturation => HSLColor.fromColor(_seed).saturation.clamp(.0, .65);
  void _custom(double h, double s) =>
      setState(() => _seed = HSLColor.fromAHSL(1, h, s, .55).toColor());
  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (widget.onSelected != null) {
        widget.onSelected!(_seed);
        if (mounted) Navigator.pop(context, true);
        return;
      }
      await widget.store.savePreferences(
        widget.store.preferences.copyWith(backgroundSeed: _seed.toARGB32()),
      );
      widget.store.announceSaved(message: '已保存背景配色');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '背景配色',
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
      children: [
        const P2PageIntro(
          eyebrow: 'COLOR · 同色系',
          title: '背景配色',
          description: '',
        ),
        const SizedBox(height: 18),
        P2FormSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '预设色系',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final entry in p2PalettePresets.entries)
                    ChoiceChip(
                      key: Key('palette-preset-${entry.key}'),
                      label: Text(entry.key),
                      avatar: CircleAvatar(
                        backgroundColor: entry.value,
                        radius: 9,
                      ),
                      selected: entry.value.toARGB32() == _seed.toARGB32(),
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _seed = entry.value),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                '自定义颜色',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('色相', style: TextStyle(fontSize: 12)),
                  SizedBox(
                    width: 76,
                    child: P2SliderText(
                      '${hue.round()}°',
                      animateChanges: false,
                      settle: _hueSettle,
                      align: TextAlign.right,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              P2Slider(
                sliderKey: const Key('palette-hue'),
                semanticLabel: '色相',
                spectrum: [
                  for (final h in [
                    0.0,
                    60.0,
                    120.0,
                    180.0,
                    240.0,
                    300.0,
                    360.0,
                  ])
                    HSLColor.fromAHSL(1, h, .55, .64).toColor(),
                ],
                value: hue,
                min: 0,
                max: 359.9,
                onChanged: _saving ? null : (v) => _custom(v, saturation),
                onChangeEnd: _saving
                    ? null
                    : (_) => setState(() => _hueSettle++),
                semanticFormatterCallback: (v) => '色相${v.round()}度',
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('色彩浓度', style: TextStyle(fontSize: 12)),
                  SizedBox(
                    width: 76,
                    child: P2SliderText(
                      '${(saturation * 100).round()}%',
                      animateChanges: false,
                      settle: _saturationSettle,
                      align: TextAlign.right,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              P2Slider(
                sliderKey: const Key('palette-saturation'),
                semanticLabel: '色彩浓度',
                spectrum: [
                  HSLColor.fromAHSL(1, hue, 0, .55).toColor(),
                  HSLColor.fromAHSL(1, hue, .65, .55).toColor(),
                ],
                value: saturation,
                min: 0,
                max: .65,
                onChanged: _saving ? null : (v) => _custom(hue, v),
                onChangeEnd: _saving
                    ? null
                    : (_) => setState(() => _saturationSettle++),
                semanticFormatterCallback: (v) => '色彩浓度${(v * 100).round()}%',
              ),
              const Text(
                '界面会将所选颜色转换为柔和背景，并自动搭配面板与文字。',
                style: TextStyle(fontSize: 12, height: 1.6),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final light = _preview(Brightness.light),
                dark = _preview(Brightness.dark);
            if (constraints.maxWidth <
                340 * MediaQuery.textScalerOf(context).scale(1)) {
              return Column(
                children: [light, const SizedBox(height: 12), dark],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: light),
                const SizedBox(width: 12),
                Expanded(child: dark),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        TextButton(
          key: const Key('palette-reset'),
          onPressed: _saving
              ? null
              : () => setState(() => _seed = const Color(p2DefaultSeed)),
          child: const Text('恢复默认雾蓝'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('palette-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '应用配色'),
        ),
      ],
    ),
  );
  Widget _preview(Brightness brightness) {
    final p = P2Palette(seed: _seed, brightness: brightness);
    return Container(
      key: Key('palette-preview-${brightness.name}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            p.dark ? '深色预览' : '浅色预览',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Text(
            '今天',
            style: TextStyle(
              color: p.ink,
              fontWeight: FontWeight.w700,
              fontSize: 24,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '示例课程',
                  style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  '08:00–08:45',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: p.selected,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(Icons.home_outlined, color: p.primary, size: 22),
          ),
        ],
      ),
    );
  }
}
