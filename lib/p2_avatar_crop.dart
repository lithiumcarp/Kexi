import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'p2_slider.dart';
import 'p2_slider_text.dart';

import 'avatar_crop.dart';
import 'local_avatar.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_visual.dart';

class P2AvatarCropPage extends StatefulWidget {
  const P2AvatarCropPage({
    super.key,
    required this.bytes,
    required this.storage,
  });
  final Uint8List bytes;
  final LocalAvatarStorage storage;
  @override
  State<P2AvatarCropPage> createState() => _AvatarCropPageState();
}

class _AvatarCropPageState extends State<P2AvatarCropPage> {
  AvatarCropState? _crop;
  bool _saving = false;
  int _zoomSettle = 0;
  String? _error;
  double _startZoom = 1;
  Offset _anchor = Offset.zero;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(widget.bytes);
      image = (await codec.getNextFrame()).image;
      final crop = AvatarCropState(
        Size(image.width.toDouble(), image.height.toDouble()),
      );
      if (mounted) setState(() => _crop = crop);
    } catch (error) {
      debugPrint('Avatar crop decode failed: $error');
      if (mounted) setState(() => _error = '图片无法读取，请返回重新选择。');
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  Future<void> _save() async {
    if (_crop == null || _saving) return;
    setState(() => _saving = true);
    try {
      final bytes = await widget.storage.crop(widget.bytes, _crop!.rect);
      if (mounted) Navigator.pop(context, bytes);
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final crop = _crop;
    return PopScope(
      canPop: !_saving,
      child: P2BrandedScaffold(
        title: '调整头像',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            36,
          ),
          children: [
            const P2PageIntro(
              eyebrow: 'PROFILE',
              title: '调整头像',
              description: '拖动照片调整位置，双指或滑杆缩放。圆圈内就是头像的显示范围。',
            ),
            const SizedBox(height: 20),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else if (crop == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final viewport = constraints.maxWidth.clamp(1.0, 360.0);
                  final scale = crop.scale(viewport);
                  return Center(
                    child: SizedBox(
                      width: viewport,
                      height: viewport,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: GestureDetector(
                          key: const Key('avatar-crop-viewport'),
                          behavior: HitTestBehavior.opaque,
                          onScaleStart: _saving
                              ? null
                              : (details) {
                                  _startZoom = crop.zoom;
                                  _anchor = crop.anchor(
                                    details.localFocalPoint -
                                        Offset(viewport / 2, viewport / 2),
                                    viewport,
                                  );
                                },
                          onScaleUpdate: _saving
                              ? null
                              : (details) => setState(
                                  () => crop.transform(
                                    _anchor,
                                    details.localFocalPoint -
                                        Offset(viewport / 2, viewport / 2),
                                    viewport,
                                    _startZoom * details.scale,
                                  ),
                                ),
                          child: Stack(
                            children: [
                              Positioned(
                                left: viewport / 2 - crop.center.dx * scale,
                                top: viewport / 2 - crop.center.dy * scale,
                                width: crop.size.width * scale,
                                height: crop.size.height * scale,
                                child: Image.memory(
                                  widget.bytes,
                                  fit: BoxFit.fill,
                                  gaplessPlayback: true,
                                  excludeFromSemantics: true,
                                ),
                              ),
                              const Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(painter: _CropMask()),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              P2SliderText(
                '缩放 ${crop.zoom.toStringAsFixed(1)} 倍',
                animateChanges: false,
                settle: _zoomSettle,
              ),
              P2Slider(
                sliderKey: const Key('avatar-crop-zoom'),
                semanticLabel: '头像缩放',
                semanticFormatterCallback: (v) => '${v.toStringAsFixed(1)} 倍',
                value: crop.zoom,
                min: 1,
                max: 4,
                label: '${crop.zoom.toStringAsFixed(1)} 倍',
                onChanged: _saving
                    ? null
                    : (value) => setState(() => crop.setZoom(value)),
                onChangeEnd: _saving
                    ? null
                    : (_) => setState(() => _zoomSettle++),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final (icon, label, delta) in [
                    (Icons.arrow_back_rounded, '照片向左移动', const Offset(1, 0)),
                    (Icons.arrow_upward_rounded, '照片向上移动', const Offset(0, 1)),
                    (
                      Icons.arrow_downward_rounded,
                      '照片向下移动',
                      const Offset(0, -1),
                    ),
                    (
                      Icons.arrow_forward_rounded,
                      '照片向右移动',
                      const Offset(-1, 0),
                    ),
                  ])
                    IconButton(
                      tooltip: label,
                      onPressed: _saving
                          ? null
                          : () => setState(
                              () => crop.move(delta * crop.side * .08),
                            ),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(icon),
                    ),
                  TextButton(
                    onPressed: _saving ? null : () => setState(crop.reset),
                    child: const Text('重置'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('avatar-crop-confirm'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? '正在裁切…' : '使用此头像'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CropMask extends CustomPainter {
  const _CropMask();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = rect.deflate(1);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect)
      ..addOval(circle);
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: .48));
    canvas.drawOval(
      circle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: .9),
    );
  }

  @override
  bool shouldRepaint(_CropMask oldDelegate) => false;
}
