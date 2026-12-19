import '../profile_background.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../local_avatar.dart';
import '../local_preferences.dart';
import '../p2_course_colors.dart';
import '../p2_haptics.dart';
import '../p2_palette.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_slider.dart';
import '../p2_store.dart';
import '../r11/r11_tokens.dart';
import '../r11/r11_widgets.dart';
import 'wallpaper_layer.dart';

/// 外观页 · 壁纸 (R12): choose/replace/remove a photo, a live preview card,
/// and blur / scrim sliders that preview while dragging and save on release.
class R12WallpaperSection extends StatefulWidget {
  const R12WallpaperSection({super.key, required this.store});
  final P2Store store;
  @override
  State<R12WallpaperSection> createState() => _R12WallpaperSectionState();
}

class _R12WallpaperSectionState extends State<R12WallpaperSection> {
  // Live slider values while a drag (or its save) is in flight.
  double? _blur, _dim;
  bool _picking = false;
  // Slider releases save one after another, never concurrently.
  Future<void> _saves = Future.value();

  P2Store get _store => widget.store;
  LocalAvatarStorage get _storage => _store.avatarStorage;

  Future<bool> _save(LocalPreferences next) async {
    try {
      await _store.savePreferences(next);
      return true;
    } catch (error) {
      if (mounted) showP2Error(context, error);
      return false;
    }
  }

  void _fail(Object error) {
    if (!mounted) return;
    if (error is PlatformException) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? '无法读取这张图片，请换一张试试')),
      );
    } else {
      showP2Error(context, error);
    }
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    String? imported;
    try {
      if (_store.preferences.profileBackgroundPhoto != null) {
        if (!await confirmProfileWallpaperOverlap(context) || !mounted) return;
      }
      final bytes = await _storage.pick(
        maxEdge: LocalAvatarStorage.wallpaperMaxEdge,
      );
      if (bytes == null || !mounted) return;
      imported = await _storage.write(bytes, wallpaper: true);
      final previous = _store.preferences.wallpaperPhoto;
      await _store.savePreferences(
        _store.preferences.copyWith(
          wallpaperPhoto: imported,
          wallpaperEnabled: true,
        ),
      );
      imported = null; // committed
      if (previous != null) await _storage.remove(previous);
    } catch (error) {
      _fail(error);
    } finally {
      // A write that never made it into preferences must not linger.
      if (imported != null) await _storage.remove(imported);
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _remove() async {
    final previous = _store.preferences.wallpaperPhoto;
    final saved = await _save(
      _store.preferences.copyWith(
        clearWallpaperPhoto: true,
        wallpaperEnabled: false,
      ),
    );
    if (saved) await _storage.remove(previous);
  }

  void _commit({double? blur, double? dim}) =>
      _saves = _saves.then((_) => _commitNow(blur: blur, dim: dim));

  Future<void> _commitNow({double? blur, double? dim}) async {
    if (!mounted) return;
    await _save(
      _store.preferences.copyWith(
        wallpaperBlur: blur == null ? null : (blur * 2).round() / 2,
        wallpaperDim: dim == null ? null : (dim * 100).round() / 100,
      ),
    );
    if (mounted) {
      setState(() {
        if (blur != null) _blur = null;
        if (dim != null) _dim = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final p = _store.preferences;
      final palette = P2Palette.of(context);
      final reduced = MediaQuery.disableAnimationsOf(context);
      final ease = reduced ? Duration.zero : const Duration(milliseconds: 280);
      final busy = _store.savingPreferences || _picking;
      final photo = p.wallpaperPhoto;
      final blur = _blur ?? p.wallpaperBlur;
      final dim = _dim ?? p.wallpaperDim;
      final on = photo != null && p.wallpaperEnabled;
      final preview = photo == null
          ? null
          : P2Wallpaper(storage: _storage, photo: photo, blur: blur, dim: dim);

      Widget slider({
        required String keyName,
        required String label,
        required String value,
        required double current,
        required double max,
        required ValueChanged<double> onChanged,
        required ValueChanged<double> onEnd,
      }) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            P2Slider(
              sliderKey: Key('wallpaper-$keyName'),
              semanticLabel: label,
              value: current.clamp(0, max).toDouble(),
              max: max,
              onChanged: _picking ? null : onChanged,
              onChangeEnd: onEnd,
              semanticFormatterCallback: (_) => value,
            ),
          ],
        ),
      );

      return Column(
        key: const Key('r12-wallpaper-section'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const R11SectionTitle('壁纸'),
          _PreviewCard(wallpaper: on ? preview : null, ease: ease),
          const SizedBox(height: 10),
          R11Group(
            children: [
              R11Row(
                key: const Key('wallpaper-pick'),
                icon: Icons.wallpaper_rounded,
                title: photo == null ? '选择图片' : '更换图片',
                subtitle: photo == null ? '从相册选一张作为应用背景' : null,
                onTap: busy ? null : _pick,
                trailing: _picking
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
              if (photo != null)
                SwitchListTile.adaptive(
                  key: const Key('wallpaper-enabled'),
                  title: const Text('显示壁纸'),
                  value: p.wallpaperEnabled,
                  onChanged: busy
                      ? null
                      : (v) {
                          P2HapticScope.selection(context);
                          _save(p.copyWith(wallpaperEnabled: v));
                        },
                ),
              AnimatedSize(
                duration: ease,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: ease,
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: !on
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          key: const ValueKey('wallpaper-controls'),
                          children: [
                            slider(
                              keyName: 'blur',
                              label: '模糊',
                              value: blur.round().toString(),
                              current: blur,
                              max: LocalPreferences.maxWallpaperBlur,
                              onChanged: (v) => setState(() => _blur = v),
                              onEnd: (v) => _commit(blur: v),
                            ),
                            slider(
                              keyName: 'dim',
                              label: '遮罩深度',
                              value: '${(dim * 100).round()}%',
                              current: dim,
                              max: LocalPreferences.maxWallpaperDim,
                              onChanged: (v) => setState(() => _dim = v),
                              onEnd: (v) => _commit(dim: v),
                            ),
                          ],
                        ),
                ),
              ),
              if (photo != null)
                R11Row(
                  key: const Key('wallpaper-remove'),
                  icon: Icons.delete_outline_rounded,
                  title: '移除壁纸',
                  onTap: busy ? null : _remove,
                  trailing: const SizedBox.shrink(),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '图片只保存在本机。遮罩越深，文字越清楚。',
            style: TextStyle(fontSize: 12, color: palette.muted),
          ),
        ],
      );
    },
  );
}

/// Miniature of the real background with one course card on top. Blur is
/// scaled to the card's size so the miniature reads like the full screen.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.wallpaper, required this.ease});
  final P2Wallpaper? wallpaper;
  final Duration ease;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final screen = MediaQuery.sizeOf(context);
    return ClipRRect(
      key: const Key('wallpaper-preview'),
      borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(R11Tokens.radiusCard),
          border: Border.all(color: palette.line, width: .8),
        ),
        child: SizedBox(
          height: 176,
          child: LayoutBuilder(
            builder: (context, box) {
              final scale = screen.width <= 0 || screen.height <= 0
                  ? 1.0
                  : (box.maxWidth / screen.width > 176 / screen.height
                            ? box.maxWidth / screen.width
                            : 176 / screen.height)
                        .clamp(.1, 1.0);
              final w = wallpaper;
              return Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedSwitcher(
                    duration: ease,
                    child: w == null
                        ? const P2PaletteGradient(key: ValueKey('gradient'))
                        : P2WallpaperLayer(
                            key: ValueKey(w.photo),
                            wallpaper: w.copyWith(blur: w.blur * scale),
                            animate: false,
                          ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: _SampleCourse(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SampleCourse extends StatelessWidget {
  const _SampleCourse();
  @override
  Widget build(BuildContext context) {
    final colors = P2CourseColors(0xFFDCE8F7, Theme.of(context).brightness);
    return ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 236),
        padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .08),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '高等数学',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '08:00–09:35 · 教学楼 A203',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
