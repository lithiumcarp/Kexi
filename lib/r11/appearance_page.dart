import 'package:flutter/material.dart';

import '../r12/animated_icons.dart';

import '../local_preferences.dart';
import '../p2_palette.dart';
import '../p2_palette_page.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_store.dart';
import '../p2_visual.dart';
import 'r11_tokens.dart';
import 'r11_widgets.dart';
import '../r12/wallpaper_section.dart';

/// 外观与动效 (R10 route "appearance"): theme, light/dark, the four glass
/// modes and blur quality,
/// motion and AI-orb docking. All values persist via LocalPreferences.
class R11AppearancePage extends StatelessWidget {
  const R11AppearancePage({super.key, required this.store});
  final P2Store store;

  Future<void> _save(BuildContext context, LocalPreferences next) async {
    try {
      await store.savePreferences(next);
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final p = store.preferences;
      final palette = P2Palette.of(context);
      final busy = store.savingPreferences;
      final h = R11Tokens.horizontal(context);
      Widget themeCard(
        String key,
        String title,
        String note,
        int seed,
        AppAppearance? appearance,
        bool dark,
      ) {
        final selected =
            p.backgroundSeed == seed &&
            (appearance == null
                ? p.appearance != AppAppearance.dark
                : p.appearance == appearance);
        final preview = P2Palette(
          seed: Color(seed),
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        return Expanded(
          child: Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              key: Key('theme-$key'),
              borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
              onTap: busy
                  ? null
                  : () => _save(
                      context,
                      p.copyWith(
                        backgroundSeed: seed,
                        appearance:
                            appearance ??
                            (p.appearance == AppAppearance.dark
                                ? AppAppearance.system
                                : p.appearance),
                      ),
                    ),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
                  border: Border.all(
                    color: selected ? palette.navSelected : palette.line,
                    width: selected ? 1.6 : .8,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 54,
                      decoration: BoxDecoration(
                        color: preview.background,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(width: 28, height: 4, color: preview.ink),
                          const SizedBox(height: 8),
                          Container(
                            height: 18,
                            decoration: BoxDecoration(
                              color: preview.surface,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      note,
                      style: TextStyle(fontSize: 11.5, color: palette.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      return P2BrandedScaffold(
        title: '外观与动效',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: EdgeInsets.fromLTRB(h, p2BackToolbarExtent + 8, h, 40),
          children: [
            const P2PageIntro(eyebrow: 'APPEARANCE', title: '外观与动效'),
            const R11SectionTitle('主题外观'),
            Row(
              children: [
                themeCard('stone', '暖石', '默认 · A2', p2A2StoneSeed, null, false),
                const SizedBox(width: 10),
                themeCard('cool', '冷石', '干净清爽', p2CoolStoneSeed, null, false),
                const SizedBox(width: 10),
                themeCard(
                  'night',
                  '深夜',
                  '低亮度',
                  p2A2StoneSeed,
                  AppAppearance.dark,
                  true,
                ),
              ],
            ),
            const SizedBox(height: 10),
            R11Group(
              children: [
                R11Row(
                  key: const Key('r11-settings-background-palette'),
                  icon: Icons.color_lens_outlined,
                  title: '更多背景配色',
                  subtitle: '雾蓝、雾绿等原有配色仍可选择',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => P2PalettePage(store: store),
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                const Expanded(child: R11SectionTitle('明暗模式')),
                R12ThemeToggleIcon(
                  active: Theme.of(context).brightness == Brightness.dark,
                  size: 22,
                ),
              ],
            ),
            SegmentedButton<AppAppearance>(
              key: const Key('appearance-mode'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: AppAppearance.system, label: Text('跟随系统')),
                ButtonSegment(value: AppAppearance.light, label: Text('浅色')),
                ButtonSegment(value: AppAppearance.dark, label: Text('深色')),
              ],
              selected: {p.appearance},
              onSelectionChanged: busy
                  ? null
                  : (v) => _save(context, p.copyWith(appearance: v.single)),
            ),
            const R11SectionTitle('高级材质'),
            R11Group(
              children: [
                for (final mode in GlassMode.values)
                  _GlassOption(
                    mode: mode,
                    selected: p.glassMode == mode,
                    enabled: !busy,
                    onTap: () => _save(context, p.copyWith(glassMode: mode)),
                  ),
              ],
            ),
            if (p.glassMode == GlassMode.frosted) ...[
              const SizedBox(height: 12),
              Text(
                '模糊质量',
                style: TextStyle(fontSize: 13, color: palette.muted),
              ),
              const SizedBox(height: 6),
              SegmentedButton<GaussianQuality>(
                key: const Key('frosted-blur-quality'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: GaussianQuality.standard,
                    label: Text('标准'),
                  ),
                  ButtonSegment(
                    value: GaussianQuality.high,
                    label: Text('高质量'),
                  ),
                ],
                selected: {p.gaussianQuality},
                onSelectionChanged: busy
                    ? null
                    : (v) =>
                          _save(context, p.copyWith(gaussianQuality: v.single)),
              ),
            ],
            const SizedBox(height: 10),
            Text('材质强度', style: TextStyle(fontSize: 13, color: palette.muted)),
            const SizedBox(height: 6),
            SegmentedButton<FrostedGlassLevel>(
              key: const Key('glass-level'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: FrostedGlassLevel.low, label: Text('轻')),
                ButtonSegment(
                  value: FrostedGlassLevel.medium,
                  label: Text('标准'),
                ),
                ButtonSegment(value: FrostedGlassLevel.high, label: Text('浓')),
              ],
              selected: {p.glassLevel},
              onSelectionChanged: busy || p.glassMode == GlassMode.off
                  ? null
                  : (v) => _save(
                      context,
                      p.copyWith(glassLevel: v.single, liquidLevel: v.single),
                    ),
            ),
            R12WallpaperSection(store: store),
            const R11SectionTitle('动效与导航'),
            R11Group(
              children: [
                SwitchListTile.adaptive(
                  key: const Key('r11-settings-reduce-motion'),
                  title: const Text('减少动态效果'),
                  subtitle: const Text('用淡入替代弹簧与大幅位移；功能不受影响'),
                  value: p.reduceMotion,
                  onChanged: busy
                      ? null
                      : (v) => _save(context, p.copyWith(reduceMotion: v)),
                ),
                SwitchListTile.adaptive(
                  key: const Key('r11-settings-orb-docked'),
                  title: const Text('AI 球跟随导航栏'),
                  subtitle: const Text('关闭后恢复可自由拖动的悬浮球'),
                  value: p.orbDocked,
                  onChanged: busy
                      ? null
                      : (v) => _save(context, p.copyWith(orbDocked: v)),
                ),
                SwitchListTile.adaptive(
                  title: const Text('触感反馈'),
                  value: p.hapticFeedback,
                  onChanged: busy
                      ? null
                      : (v) => _save(context, p.copyWith(hapticFeedback: v)),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _GlassOption extends StatelessWidget {
  const _GlassOption({
    required this.mode,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });
  final GlassMode mode;
  final bool selected, enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final (icon, note) = switch (mode) {
      GlassMode.auto => (Icons.auto_mode_rounded, '按设备性能选档，持续卡顿时询问是否降档'),
      GlassMode.off => (Icons.crop_square_rounded, '纯色实底，不运行任何模糊或折射'),
      GlassMode.frosted => (Icons.blur_on_rounded, '支持两档顶栏模糊'),
      GlassMode.liquid => (Icons.water_drop_outlined, '着色器折射；不支持或过慢时退回毛玻璃'),
    };
    return R11Row(
      key: Key('glass-mode-${mode.name}'),
      icon: icon,
      iconColor: selected ? palette.navSelected : null,
      title: mode.label,
      subtitle: note,
      onTap: enabled && !selected ? onTap : (selected ? () {} : null),
      trailing: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        color: selected ? palette.navSelected : palette.muted,
      ),
    );
  }
}
