import 'package:flutter/material.dart';

import 'local_preferences.dart';
import 'p2_csv_import.dart';
import 'p2_effects.dart';
import 'p2_liquid_glass.dart';
import 'p2_my.dart' show P2ProfilePage;
import 'p2_palette.dart';
import 'p2_palette_page.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_store.dart';
import 'p2_setup_progress.dart';
import 'p2_top_blur.dart';
import 'p2_theme.dart';
import 'p2_visual.dart';
import 'p2_device_visual_card.dart';

/// Only first-use setup explicitly opts into these stages. Missing preferences
/// on an existing installation mean done, so updates never force a new tour.
class P2OptionalSetup extends StatefulWidget {
  const P2OptionalSetup({super.key, required this.store});
  final P2Store store;
  @override
  State<P2OptionalSetup> createState() => _OptionalSetupState();
}

class _OptionalSetupState extends State<P2OptionalSetup> {
  bool _importing = false;
  bool _csvRouteOpen = false;
  @override
  void initState() {
    super.initState();
    if (widget.store.preferences.setupCsvPending) {
      _importing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _importCsv());
    }
  }

  Future<void> _importCsv() async {
    if (!mounted || _csvRouteOpen) return;
    _csvRouteOpen = true;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => P2CsvImportPage(store: widget.store)),
    );
    _csvRouteOpen = false;
    if (!mounted) return;
    try {
      await widget.store.savePreferences(
        widget.store.preferences.copyWith(setupCsvPending: false),
      );
      if (mounted) setState(() => _importing = false);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    }
  }

  Future<void> _finish() => widget.store.savePreferences(
    widget.store.preferences.copyWith(
      optionalSetupStage: OptionalSetupStage.done,
      setupCsvPending: false,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_importing) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: _importCsv,
            child: const Text('继续CSV导入'),
          ),
        ),
      );
    }
    if (widget.store.preferences.optionalSetupStage ==
        OptionalSetupStage.profile) {
      return P2ProfilePage(
        key: const Key('setup-profile'),
        store: widget.store,
        onboarding: true,
        onSkip: _finish,
        onSetupBack: () async {
          try {
            await widget.store.savePreferences(
              widget.store.preferences.copyWith(
                optionalSetupStage: OptionalSetupStage.appearance,
              ),
            );
          } catch (error) {
            if (context.mounted) showP2Error(context, error);
          }
        },
      );
    }
    return P2AppearanceSetup(store: widget.store);
  }
}

class P2AppearanceSetup extends StatefulWidget {
  const P2AppearanceSetup({super.key, required this.store});
  final P2Store store;
  @override
  State<P2AppearanceSetup> createState() => _AppearanceSetupState();
}

class _AppearanceSetupState extends State<P2AppearanceSetup> {
  late LocalPreferences _draft = widget.store.preferences;
  bool _saving = false;
  Future<void> _next({bool skip = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final current = widget.store.preferences;
      await widget.store.savePreferences(
        current.copyWith(
          optionalSetupStage: OptionalSetupStage.profile,
          frostedGlass: skip ? current.frostedGlass : _draft.frostedGlass,
          liquidGlass: skip ? current.liquidGlass : _draft.liquidGlass,
          glassLevel: skip ? current.glassLevel : _draft.glassLevel,
          liquidLevel: skip ? current.liquidLevel : _draft.liquidLevel,
          gaussianQuality: skip
              ? current.gaussianQuality
              : _draft.gaussianQuality,
          appearance: skip ? current.appearance : _draft.appearance,
          backgroundSeed: skip ? current.backgroundSeed : _draft.backgroundSeed,
        ),
      );
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = switch (_draft.appearance) {
      AppAppearance.system => MediaQuery.platformBrightnessOf(context),
      AppAppearance.light => Brightness.light,
      AppAppearance.dark => Brightness.dark,
    };
    // Preview the entire page immediately. Persistence still happens only
    // when applying, so skipping keeps the previously saved preferences.
    return Theme(
      data: p2AppTheme(brightness, _draft.backgroundSeed),
      child: P2SystemAppearance(
        child: P2EffectsScope(
          frostedGlass: _draft.frostedGlass,
          liquidGlass: _draft.liquidGlass,
          gaussianQuality: _draft.glassMode == GlassMode.liquid
              ? GaussianQuality.high
              : _draft.gaussianQuality,
          glassLevel: _draft.glassLevel,
          liquidLevel: _draft.liquidLevel,
          child: Builder(
            builder: (context) => P2BrandedScaffold(
              title: '界面设置',
              body: P2PageList(
                padding: const EdgeInsets.fromLTRB(
                  18,
                  p2ToolbarExtent + 8,
                  18,
                  36,
                ),
                children: [
                  const P2SetupProgress(step: 3),
                  const P2PageIntro(
                    eyebrow: 'YOUR STYLE',
                    title: '界面设置',
                    description: '',
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const Key('setup-appearance-skip'),
                      onPressed: _saving ? null : () => _next(skip: true),
                      child: const Text('暂时跳过'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  P2SetupMaterialPreview(preferences: _draft),
                  const SizedBox(height: 18),
                  P2DeviceVisualCard(
                    preferences: _draft,
                    onSelect: (preset) =>
                        setState(() => _draft = preset.apply(_draft)),
                    onDetected: (advice) {
                      // Never replace an explicit choice made while detection was pending.
                      if (identical(_draft, widget.store.preferences)) {
                        setState(() => _draft = advice.profile.apply(_draft));
                      }
                    },
                  ),
                  const SizedBox(height: 18),
                  P2FormSection(
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile(
                            key: const Key('setup-advanced-material'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('高级材质'),
                            value: _draft.frostedGlass,
                            onChanged: _saving
                                ? null
                                : (v) => setState(
                                    () => _draft = _draft.copyWith(
                                      frostedGlass: v,
                                    ),
                                  ),
                          ),
                          SwitchListTile(
                            key: const Key('setup-liquid-glass'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('液态玻璃'),
                            subtitle: !_draft.frostedGlass
                                ? const Text('先开启高级材质')
                                : null,
                            value: _draft.liquidGlass,
                            onChanged: _saving || !_draft.frostedGlass
                                ? null
                                : (v) => setState(
                                    () => _draft = _draft.copyWith(
                                      liquidGlass: v,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '高斯模糊质量',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final q in [
                                GaussianQuality.standard,
                                GaussianQuality.high,
                              ])
                                ChoiceChip(
                                  key: Key('setup-quality-${q.name}'),
                                  label: Text(
                                    q == GaussianQuality.standard
                                        ? '标准'
                                        : '高质量',
                                  ),
                                  selected: _draft.gaussianQuality == q,
                                  onSelected: _saving || !_draft.frostedGlass
                                      ? null
                                      : (_) => setState(
                                          () => _draft = _draft.copyWith(
                                            gaussianQuality: q,
                                          ),
                                        ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _draft.gaussianQuality == GaussianQuality.standard
                                ? '标准兼顾清晰与流畅。'
                                : '高质量的渐变更细腻，处理开销较高。',
                            style: const TextStyle(fontSize: 12, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  P2FormSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '明暗与背景配色',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final mode in AppAppearance.values)
                              ChoiceChip(
                                key: Key('setup-appearance-${mode.name}'),
                                label: Text(switch (mode) {
                                  AppAppearance.system => '跟随系统',
                                  AppAppearance.light => '浅色',
                                  AppAppearance.dark => '深色',
                                }),
                                selected: _draft.appearance == mode,
                                onSelected: _saving
                                    ? null
                                    : (_) => setState(
                                        () => _draft = _draft.copyWith(
                                          appearance: mode,
                                        ),
                                      ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final entry in p2PalettePresets.entries)
                              ChoiceChip(
                                key: Key('setup-palette-${entry.key}'),
                                label: Text(entry.key),
                                avatar: CircleAvatar(
                                  radius: 8,
                                  backgroundColor: entry.value,
                                ),
                                selected:
                                    _draft.backgroundSeed ==
                                    entry.value.toARGB32(),
                                onSelected: _saving
                                    ? null
                                    : (_) => setState(
                                        () => _draft = _draft.copyWith(
                                          backgroundSeed: entry.value
                                              .toARGB32(),
                                        ),
                                      ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          key: const Key('setup-custom-palette'),
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).push<bool>(
                                  MaterialPageRoute(
                                    builder: (_) => P2PalettePage(
                                      store: widget.store,
                                      initialSeed: Color(_draft.backgroundSeed),
                                      onSelected: (seed) {
                                        if (mounted) {
                                          setState(
                                            () => _draft = _draft.copyWith(
                                              backgroundSeed: seed.toARGB32(),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                ),
                          icon: const Icon(Icons.palette_outlined),
                          label: const Text('自定义配色 · 查看深浅背景'),
                        ),
                        const Text(
                          '深浅背景保持同一色系，文字与面板自动搭配。',
                          style: TextStyle(fontSize: 12, height: 1.6),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('setup-appearance-save'),
                    onPressed: _saving ? null : _next,
                    child: Text(_saving ? '保存中…' : '应用设置 · 下一步'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const Key('setup-appearance-skip-bottom'),
                    onPressed: _saving ? null : () => _next(skip: true),
                    child: const Text('暂时跳过 · 使用默认设置'),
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

/// Real material widgets over labelled synthetic content; no fake glass image.
class P2SetupMaterialPreview extends StatelessWidget {
  const P2SetupMaterialPreview({super.key, required this.preferences});
  final LocalPreferences preferences;
  @override
  Widget build(BuildContext context) {
    final brightness = switch (preferences.appearance) {
      AppAppearance.system => MediaQuery.platformBrightnessOf(context),
      AppAppearance.light => Brightness.light,
      AppAppearance.dark => Brightness.dark,
    };
    final palette = P2Palette(
      seed: Color(preferences.backgroundSeed),
      brightness: brightness,
    );
    final textScale = MediaQuery.textScalerOf(context);
    final titleExtent = (textScale.scale(24) * 1.2 + 24).clamp(56.0, 120.0);
    final sampleExtent = (textScale.scale(12) * 1.4 + 8).clamp(30.0, 80.0);
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: brightness,
        extensions: [palette],
        colorScheme: palette.scheme,
      ),
      child: P2EffectsScope(
        frostedGlass: preferences.frostedGlass,
        liquidGlass: preferences.liquidGlass,
        gaussianQuality: preferences.glassMode == GlassMode.liquid
            ? GaussianQuality.high
            : preferences.gaussianQuality,
        glassLevel: preferences.glassLevel,
        liquidLevel: preferences.liquidLevel,
        child: Builder(
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '材质与背景预览 · 示例',
                style: TextStyle(fontSize: 12, color: palette.muted),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAliasWithSaveLayer,
                child: SizedBox(
                  key: const Key('setup-material-preview'),
                  height: titleExtent + 2 * (sampleExtent + 8) + 60,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: palette.background),
                      Padding(
                        padding: EdgeInsets.fromLTRB(12, titleExtent, 12, 60),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < 2; i++) ...[
                              Container(
                                height: sampleExtent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: i.isEven
                                      ? palette.selected
                                      : palette.surface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '示例课程 ${i + 1}  ·  学习安排',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.ink,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ],
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: titleExtent,
                        child: preferences.frostedGlass
                            ? const P2ProgressiveTopBackdrop(
                                fullBlurEnd: 8,
                                compact: true,
                              )
                            : ColoredBox(color: palette.background),
                      ),
                      Positioned(
                        top: 18,
                        left: 18,
                        child: Text(
                          '今天',
                          style: TextStyle(
                            color: palette.ink,
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 12,
                        child: P2LiquidGlass(
                          radius: 24,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Icon(
                                  Icons.home_outlined,
                                  color: palette.primary,
                                ),
                                Icon(
                                  Icons.calendar_month_outlined,
                                  color: palette.ink,
                                ),
                                Icon(Icons.person_outline, color: palette.ink),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
