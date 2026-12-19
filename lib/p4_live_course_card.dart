import 'package:flutter/material.dart';

/// Illustrative layout. Vendor templates choose their own typography/wrapping.
/// Phase transitions are local; nothing ticks while the page is idle.
class CourseLivePreview extends StatefulWidget {
  const CourseLivePreview({
    super.key,
    this.reduceMotion = false,
    this.location = '7号楼 A605',
  });
  final bool reduceMotion;
  final String location;
  @override
  State<CourseLivePreview> createState() => _CourseLivePreviewState();
}

class _CourseLivePreviewState extends State<CourseLivePreview> {
  int _phase = 1;
  bool _collapsed = false;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduce =
        widget.reduceMotion || MediaQuery.disableAnimationsOf(context);
    final phase = ['即将上课', '正在上课', '即将下课'][_phase];
    final digits = ['08:32', '12:35', '04:52'][_phase];
    final timeLabel = ['距上课', '下课', '距下课'][_phase];
    final location = widget.location.trim().isEmpty
        ? '地点未填写'
        : widget.location.trim();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (var i = 0; i < 3; i++)
              ChoiceChip(
                label: Text(['课前', '课中', '课末'][i]),
                selected: _phase == i,
                onSelected: (_) => setState(() {
                  _phase = i;
                  _collapsed = false;
                }),
                showCheckmark: false,
                visualDensity: VisualDensity.standard,
              ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: scheme.primary.withValues(alpha: .13)),
          ),
          child: _PreviewSize(
            reduceMotion: reduce,
            child: _collapsed
                ? TextButton.icon(
                    onPressed: () => setState(() => _collapsed = false),
                    icon: const Icon(Icons.unfold_more_rounded),
                    label: const Text('重新展开示意'),
                  )
                : AnimatedSwitcher(
                    duration: Duration(milliseconds: reduce ? 0 : 300),
                    reverseDuration: Duration(milliseconds: reduce ? 0 : 180),
                    switchInCurve: const Cubic(.16, 1, .3, 1),
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, .035),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Column(
                      key: ValueKey(_phase),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '示例课程',
                                    style: TextStyle(
                                      fontSize: 21,
                                      height: 1.4,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    phase,
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 12,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              Icons.menu_book_rounded,
                              size: 28,
                              color: scheme.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          '地点',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          location,
                          key: const Key('live-preview-location'),
                          softWrap: true,
                          style: TextStyle(
                            fontSize: location.length > 17 ? 23 : 27,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.3,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Divider(height: 1, color: scheme.outlineVariant),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final timer = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  timeLabel,
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 11,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  digits,
                                  style: TextStyle(
                                    color: scheme.primary,
                                    fontSize: 25,
                                    height: 1.2,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            );
                            final action = TextButton.icon(
                              onPressed: () =>
                                  setState(() => _collapsed = true),
                              icon: const Icon(
                                Icons.view_sidebar_rounded,
                                size: 17,
                              ),
                              label: const Text('收起本节'),
                              style: TextButton.styleFrom(
                                backgroundColor: scheme.primary.withValues(
                                  alpha: .08,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                              ),
                            );
                            if (constraints.maxWidth < 250 * scale) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  timer,
                                  const SizedBox(height: 12),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: action,
                                  ),
                                ],
                              );
                            }
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                timer,
                                const SizedBox(width: 12),
                                action,
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '样式示意 · 实际排版、字号与行数由手机系统决定',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

/// A zero-duration AnimatedSize can invalidate itself during layout in the
/// current Flutter runtime. Reduced motion bypasses the renderer entirely.
class _PreviewSize extends StatelessWidget {
  const _PreviewSize({required this.reduceMotion, required this.child});
  final bool reduceMotion;
  final Widget child;
  @override
  Widget build(BuildContext context) => reduceMotion
      ? child
      : AnimatedSize(
          duration: const Duration(milliseconds: 360),
          curve: const Cubic(.2, .8, .2, 1),
          alignment: Alignment.topCenter,
          child: child,
        );
}
