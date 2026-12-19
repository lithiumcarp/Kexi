import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../local_avatar.dart';
import '../local_preferences.dart';
import '../p2_palette.dart';

/// R12 custom wallpaper: what to paint behind the app.
///
/// Equality covers every visual input, so [P2WallpaperScope] only notifies
/// (and layers only rebuild) when the photo, blur or scrim really changed.
@immutable
class P2Wallpaper {
  const P2Wallpaper({
    required this.storage,
    required this.photo,
    this.blur = LocalPreferences.defaultWallpaperBlur,
    this.dim = LocalPreferences.defaultWallpaperDim,
  });

  /// The active wallpaper for [preferences], or null when it is switched off
  /// or no photo was chosen (callers then keep the palette gradient).
  static P2Wallpaper? fromPreferences(
    LocalPreferences preferences,
    LocalAvatarStorage storage,
  ) => preferences.showsWallpaper
      ? P2Wallpaper(
          storage: storage,
          photo: preferences.wallpaperPhoto!,
          blur: preferences.wallpaperBlur,
          dim: preferences.wallpaperDim,
        )
      : null;

  final LocalAvatarStorage storage;
  final String photo;
  final double blur, dim;

  P2Wallpaper copyWith({double? blur, double? dim}) => P2Wallpaper(
    storage: storage,
    photo: photo,
    blur: blur ?? this.blur,
    dim: dim ?? this.dim,
  );

  @override
  bool operator ==(Object other) =>
      other is P2Wallpaper &&
      identical(other.storage, storage) &&
      other.photo == photo &&
      other.blur == blur &&
      other.dim == dim;

  @override
  int get hashCode => Object.hash(identityHashCode(storage), photo, blur, dim);
}

/// Publishes the active wallpaper to every background below the app root
/// (main shell, motion snapshots, secondary pages) without threading the
/// store through widgets that do not own it.
class P2WallpaperScope extends InheritedWidget {
  const P2WallpaperScope({
    super.key,
    required this.wallpaper,
    required super.child,
  });
  final P2Wallpaper? wallpaper;

  static P2Wallpaper? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<P2WallpaperScope>()?.wallpaper;

  @override
  bool updateShouldNotify(P2WallpaperScope oldWidget) =>
      wallpaper != oldWidget.wallpaper;
}

/// The palette gradient every surface used before R12.
class P2PaletteGradient extends StatelessWidget {
  const P2PaletteGradient({super.key, this.child});
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.background, palette.backgroundEnd],
        ),
      ),
      child: child,
    );
  }
}

/// Full-bleed app background: the wallpaper when [P2WallpaperScope] has one,
/// otherwise exactly the old palette gradient.
class P2AppBackground extends StatelessWidget {
  const P2AppBackground({super.key});
  @override
  Widget build(BuildContext context) {
    final wallpaper = P2WallpaperScope.of(context);
    return wallpaper == null
        ? const P2PaletteGradient()
        : P2WallpaperLayer(wallpaper: wallpaper);
  }
}

/// Blurred photo + scrim. Expands to its constraints.
///
/// The photo and its blur sit in their own [RepaintBoundary]: content
/// scrolling above, or a scrim change, never re-records the blurred layer.
/// Only a new photo or a new blur value repaints it.
class P2WallpaperLayer extends StatelessWidget {
  const P2WallpaperLayer({
    super.key,
    required this.wallpaper,
    this.animate = true,
  });
  final P2Wallpaper wallpaper;

  /// Ease saved blur/scrim changes in. Previews driven by a slider pass
  /// false so the picture tracks the finger 1:1.
  final bool animate;

  static const _ease = Duration(milliseconds: 240);

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final duration = !animate || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _ease;
    final scrim = dark ? Colors.black : palette.background;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Shown while the photo decodes, and if the file has gone missing.
        const P2PaletteGradient(),
        // R12d: the full-screen background is blurred ONCE into a small
        // texture and then only drawn. A live ImageFiltered re-ran a
        // full-screen Gaussian on every composite (Impeller has no raster
        // cache) and stacked 2-3x under shell, tab and route layers.
        // Slider previews (animate: false) stay live so they track 1:1.
        if (animate && wallpaper.blur >= .05)
          RepaintBoundary(
            child: _PrebluredWallpaper(
              key: ValueKey((wallpaper.photo, wallpaper.blur)),
              storage: wallpaper.storage,
              photo: wallpaper.photo,
              sigma: wallpaper.blur,
              reduced: MediaQuery.disableAnimationsOf(context),
            ),
          )
        else
          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: wallpaper.blur),
              duration: duration,
              curve: Curves.easeOutCubic,
              child: _WallpaperPhoto(
                key: ValueKey(wallpaper.photo),
                storage: wallpaper.storage,
                photo: wallpaper.photo,
              ),
              builder: (context, sigma, photo) => sigma < .05
                  ? photo!
                  : ClipRect(
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: sigma,
                          sigmaY: sigma,
                          tileMode: TileMode.clamp,
                        ),
                        child: photo,
                      ),
                    ),
            ),
          ),
        TweenAnimationBuilder<double>(
          tween: Tween(end: wallpaper.dim),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (context, dim, _) => dim <= 0
              ? const SizedBox.shrink()
              : ColoredBox(color: scrim.withValues(alpha: dim)),
        ),
      ],
    );
  }
}

class _WallpaperPhoto extends StatelessWidget {
  const _WallpaperPhoto({
    super.key,
    required this.storage,
    required this.photo,
  });
  final LocalAvatarStorage storage;
  final String photo;

  Widget _image(BuildContext context, File file) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Image.file(
      file,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      // A fresh decode fades in over the gradient; cached frames and
      // reduced motion appear at once.
      frameBuilder: (context, child, frame, synchronous) =>
          synchronous || reduced
          ? child
          : AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOut,
              child: child,
            ),
      errorBuilder: (context, error, stack) => const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    File? cached;
    try {
      cached = storage.cachedFile(photo);
    } on ArgumentError {
      return const SizedBox.shrink();
    }
    if (cached != null) return _image(context, cached);
    return FutureBuilder<File>(
      future: storage.file(photo),
      builder: (context, snapshot) => snapshot.hasData
          ? _image(context, snapshot.data!)
          : const SizedBox.shrink(),
    );
  }
}

/// Decodes the photo at a small size and bakes the Gaussian into it once.
/// Bilinear upscaling of a blurred image is visually identical to blurring
/// at full size, at a fraction of the memory and with zero per-frame cost.
class _PrebluredWallpaper extends StatefulWidget {
  const _PrebluredWallpaper({
    super.key,
    required this.storage,
    required this.photo,
    required this.sigma,
    required this.reduced,
  });
  final LocalAvatarStorage storage;
  final String photo;
  final double sigma;
  final bool reduced;
  @override
  State<_PrebluredWallpaper> createState() => _PrebluredWallpaperState();
}

class _PrebluredWallpaperState extends State<_PrebluredWallpaper> {
  static final _cache = <(String, double), ui.Image>{};
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    final hit = _cache[(widget.photo, widget.sigma)];
    if (hit != null) {
      _image = hit;
    } else {
      _bake();
    }
  }

  Future<void> _bake() async {
    try {
      final file = await widget.storage.file(widget.photo);
      final bytes = await file.readAsBytes();
      // 1/3 of a 1080p-wide screen; the blur hides the resolution.
      const width = 360;
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: width);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final src = frame.image;
      final scale = width / 1080;
      final sigma = (widget.sigma * scale * 3).clamp(.5, 40.0);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(
        src,
        Offset.zero,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.clamp,
          ),
      );
      final picture = recorder.endRecording();
      final baked = await picture.toImage(src.width, src.height);
      picture.dispose();
      src.dispose();
      if (_cache.length >= 2) {
        final old = _cache.keys.first;
        _cache.remove(old);
      }
      _cache[(widget.photo, widget.sigma)] = baked;
      if (mounted) setState(() => _image = baked);
    } catch (_) {
      // Missing/corrupt file: the palette gradient underneath shows.
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return AnimatedOpacity(
      opacity: image == null ? 0 : 1,
      duration: widget.reduced
          ? Duration.zero
          : const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      child: image == null
          ? const SizedBox.expand()
          : RawImage(
              image: image,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              filterQuality: FilterQuality.medium,
            ),
    );
  }
}
