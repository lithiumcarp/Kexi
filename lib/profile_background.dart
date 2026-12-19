import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import 'local_avatar.dart';
import 'p2_store.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_effects.dart';
import 'p2_palette.dart';

Future<bool> confirmProfileWallpaperOverlap(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('两种背景将同时显示'),
        content: const Text('壁纸与资料背景图叠加后，可能在个人资料界面产生异常显示效果。你可以随时移除其中一项。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('继续设置'),
          ),
        ],
      ),
    ) ??
    false;

/// A bounded image layer. Gaussian blur affects the image only.
class ProfileBackgroundLayer extends StatelessWidget {
  const ProfileBackgroundLayer({
    super.key,
    required this.store,
    this.card = false,
    this.pullDistance,
  });
  final P2Store store;
  final bool card;
  final ValueListenable<double>? pullDistance;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final photo = store.preferences.profileBackgroundPhoto;
      if (photo == null) return const SizedBox.shrink();
      return FutureBuilder<File>(
        future: store.avatarStorage.file(photo),
        builder: (context, file) {
          if (!file.hasData) return const SizedBox.shrink();
          return ProfileBackgroundImage(
            image: ResizeImage.resizeIfNeeded(
              card ? 900 : 1200,
              null,
              FileImage(file.data!),
            ),
            card: card,
            pullDistance: card ? null : pullDistance,
          );
        },
      );
    },
  );
}

/// Crossfades adjacent Gaussian levels, then fades their composite to zero.
/// Every filter and the final composite have explicit bounds: a blur cannot
/// paint outside its opacity mask on Impeller.
class ProfileBackgroundImage extends StatelessWidget {
  const ProfileBackgroundImage({
    super.key,
    required this.image,
    this.card = false,
    this.pullDistance,
  });
  final ImageProvider image;
  final bool card;
  final ValueListenable<double>? pullDistance;

  static Shader _fade(Rect rect, double start, double end) {
    const steps = 16;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        for (var i = 0; i <= steps; i++)
          Colors.white.withValues(alpha: 1 - _smooth(i / steps)),
      ],
      stops: [
        for (var i = 0; i <= steps; i++) start + (end - start) * i / steps,
      ],
    ).createShader(rect);
  }

  static double _smooth(double t) => t * t * t * (t * (6 * t - 15) + 10);

  Widget _image(double sigma, double scale) {
    Widget photo = Image(
      image: image,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    // Scale the source inside every fixed blur/fade mask, never the mask itself.
    if (!card && pullDistance != null) {
      photo = Transform.scale(
        key: const Key('profile-cover-zoom'),
        scale: scale,
        alignment: Alignment.topCenter,
        child: photo,
      );
    }
    if (sigma == 0) return photo;
    return ClipRect(
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.clamp,
        ),
        child: photo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (card || pullDistance == null) return _build(context, 1);
    return ValueListenableBuilder<double>(
      valueListenable: pullDistance!,
      builder: (context, distance, _) {
        final pull = MediaQuery.disableAnimationsOf(context)
            ? 0.0
            : distance.clamp(0.0, double.infinity);
        return _build(context, 1 + .22 * pull / (pull + 160));
      },
    );
  }

  Widget _build(BuildContext context, double scale) {
    final levels = card
        ? const [2.0, 5.0, 9.0]
        : const [0.0, 3.0, 7.0, 12.0, 18.0];
    final blurStart = card ? 0.0 : .78;
    final interval = (card ? .88 : .20) / (levels.length - 1);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: ClipRect(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => _fade(rect, card ? .10 : .78, .98),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: [
                  _image(levels.last, scale),
                  // The opaque, most-blurred layer is behind all the others.
                  // Each sharper layer reaches zero before the next blur step,
                  // so sharp details cannot leak through the lower half.
                  for (var i = levels.length - 2; i >= 0; i--)
                    ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => _fade(
                        rect,
                        blurStart + interval * i,
                        blurStart + interval * (i + 1),
                      ),
                      child: _image(levels[i], scale),
                    ),
                  ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor
                        .withValues(alpha: card ? .44 : .12),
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

/// Profile-only frosting. Keep contrast even over bright, detailed cover art.
class ProfileFrostedSurface extends StatelessWidget {
  const ProfileFrostedSurface({
    super.key,
    required this.child,
    this.enabled = true,
    this.radius = 999,
    this.isCard = false,
  });
  final Widget child;
  final bool enabled;
  final double radius;
  final bool isCard;
  // Paint the frosting exactly inside the button's visible capsule, while
  // retaining a 48 dp touch target. Padded tap targets would add a second rim.
  static const buttonStyle = ButtonStyle(
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    minimumSize: WidgetStatePropertyAll(Size(0, 48)),
    shape: WidgetStatePropertyAll(StadiumBorder()),
  );

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final palette = P2Palette.of(context);
    final glass = P2EffectsScope.enabledOf(context);
    final live =
        glass &&
        !P2BackdropIsolation.activeOf(context) &&
        !P2BackdropSampling.suspendedOf(context);
    final surface = ColoredBox(
      color: palette.surface.withValues(
        alpha: glass
            ? (isCard ? (palette.dark ? .82 : .90) : (palette.dark ? .72 : .80))
            : 1,
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: live
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: P2EffectsScope.sigmaOf(context, 16),
                sigmaY: P2EffectsScope.sigmaOf(context, 16),
                tileMode: TileMode.clamp,
              ),
              child: surface,
            )
          : surface,
    );
  }
}

class ProfileBackgroundPicker extends StatefulWidget {
  const ProfileBackgroundPicker({super.key, required this.store});
  final P2Store store;
  @override
  State<ProfileBackgroundPicker> createState() =>
      _ProfileBackgroundPickerState();
}

class _ProfileBackgroundPickerState extends State<ProfileBackgroundPicker> {
  bool busy = false;
  Future<void> change({bool remove = false}) async {
    if (busy) return;
    setState(() => busy = true);
    String? imported;
    final store = widget.store;
    try {
      if (!remove && store.preferences.wallpaperPhoto != null) {
        if (!await confirmProfileWallpaperOverlap(context) || !mounted) return;
      }
      if (!remove) {
        final bytes = await store.avatarStorage.pick(
          maxEdge: LocalAvatarStorage.wallpaperMaxEdge,
        );
        if (bytes == null || !mounted) return;
        imported = await store.avatarStorage.write(bytes, wallpaper: true);
      }
      final old = store.preferences.profileBackgroundPhoto;
      await store.savePreferences(
        store.preferences.copyWith(
          profileBackgroundPhoto: imported,
          clearProfileBackgroundPhoto: remove,
        ),
      );
      imported = null;
      if (old != store.preferences.wallpaperPhoto) {
        await store.avatarStorage.remove(old);
      }
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (imported != null) await store.avatarStorage.remove(imported);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileFrostedSurface(
          enabled: widget.store.preferences.profileBackgroundPhoto != null,
          child: OutlinedButton.icon(
            key: const Key('profile-background-pick'),
            style: widget.store.preferences.profileBackgroundPhoto != null
                ? ProfileFrostedSurface.buttonStyle
                : null,
            onPressed: busy ? null : change,
            icon: const Icon(Icons.wallpaper_rounded),
            label: Text(busy ? '正在保存…' : '设置资料背景图'),
          ),
        ),
        if (widget.store.preferences.profileBackgroundPhoto != null) ...[
          const SizedBox(height: 8),
          ProfileFrostedSurface(
            child: TextButton(
              style: ProfileFrostedSurface.buttonStyle,
              onPressed: busy ? null : () => change(remove: true),
              child: const Text('移除资料背景图'),
            ),
          ),
        ],
      ],
    ),
  );
}
