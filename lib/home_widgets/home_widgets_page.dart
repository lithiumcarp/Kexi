import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../p2_palette.dart';
import '../p2_visual.dart';
import 'home_widget_bridge.dart';

class HomeWidgetsPage extends StatefulWidget {
  const HomeWidgetsPage({super.key, this.prepare});
  final Future<void> Function()? prepare;
  @override
  State<HomeWidgetsPage> createState() => _HomeWidgetsPageState();
}

class _HomeWidgetsPageState extends State<HomeWidgetsPage>
    with WidgetsBindingObserver {
  bool _darkPreview = false, _busy = false, _pinSupported = false;
  bool _showUpcoming = false;
  String _design = 'countdown', _size = 'small';
  static const _styles = {
    'calendar': '日历留白',
    'countdown': '时间优先',
    'agenda': '课程清单',
  };
  static const _sizes = {'small': '2 × 2', 'wide': '4 × 2', 'list': '4 × 4'};
  int _count = 0, _receipt = 0;
  String? _feedback;
  Timer? _poll;
  int _polls = 0;
  bool _checking = false;
  bool _hasPinAttempt = false;
  final _guideKey = GlobalKey();
  bool _guideOpen = false;
  void _showGuide() {
    setState(() => _guideOpen = !_guideOpen);
    if (!_guideOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _guideKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          alignment: 0.1,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(prepare: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      if (_feedback != null) _watchReceipt();
    } else {
      _poll?.cancel();
    }
  }

  Future<void> _load({bool prepare = false}) async {
    if (_checking) return;
    _checking = true;
    try {
      if (prepare) {
        try {
          await widget.prepare?.call().timeout(const Duration(seconds: 8));
        } catch (_) {}
      }
      final status = await HomeWidgetBridge.status().timeout(
        const Duration(seconds: 8),
      );
      if (!mounted) return;
      final received = status['pinConfirmedAt'] as int? ?? 0;
      setState(() {
        _pinSupported = status['pinSupported'] == true;
        _count = status['count'] as int? ?? 0;
        if (received > _receipt && _hasPinAttempt) {
          _feedback = '已添加到桌面，课表与外观已保存。';
          _poll?.cancel();
        } else if (_feedback != null && status['pinState'] == 'waiting') {
          _feedback = '等待桌面确认。若未出现弹窗或已取消，请长按桌面空白处 → 小组件 → 安卓小组件（部分机型）→ 课汐。';
        }
        _receipt = received;
      });
    } catch (_) {
      if (mounted && prepare) {
        setState(
          () => _feedback = '暂时无法读取桌面状态，可长按桌面空白处 → 小组件 → 安卓小组件（部分机型）→ 课汐。',
        );
      }
    } finally {
      _checking = false;
    }
  }

  void _watchReceipt() {
    _poll?.cancel();
    _polls = 0;
    _poll = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (++_polls > 15) {
        timer.cancel();
        return;
      }
      _load();
    });
  }

  Future<void> _pin(String size) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = '正在准备课表并打开组件设置…';
    });
    try {
      // A failed cache refresh must still allow native settings and launcher help.
      try {
        await widget.prepare?.call().timeout(const Duration(seconds: 8));
      } catch (_) {}
      final status = await HomeWidgetBridge.status().timeout(
        const Duration(seconds: 8),
      );
      _receipt = status['pinConfirmedAt'] as int? ?? 0;
      _hasPinAttempt = true;
      final opened = await HomeWidgetBridge.pin(
        size,
        design: _design,
        theme: _darkPreview ? 'dark' : 'light',
        upcoming: size == 'list' ? _showUpcoming : null,
      ).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(
        () => _feedback = opened
            ? '已打开组件设置。选择课表与外观，再确认添加；桌面确认后才会完成。'
            : '此桌面不支持直接添加。请长按桌面空白处 → 小组件 → 安卓小组件（部分机型）→ 课汐。',
      );
      if (opened) _watchReceipt();
    } catch (_) {
      if (mounted) {
        setState(
          () => _feedback = '暂时无法请求添加。请长按桌面空白处 → 小组件 → 安卓小组件（部分机型）→ 课汐。',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return P2BrandedScaffold(
      title: '桌面小组件',
      onBack: () => Navigator.maybePop(context),
      bottomBar: _feedback == null
          ? null
          : P2ActionBar(
              child: Semantics(
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    Text(
                      _feedback!,
                      key: const Key('widget-pin-feedback'),
                      style: TextStyle(color: p.ink, height: 1.5, fontSize: 13),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _load(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('检查添加结果'),
                    ),
                  ],
                ),
              ),
            ),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          P2PageIntro(
            title: '桌面小组件',
            description: _count > 0 ? '已添加 $_count 个' : '',
          ),
          const SizedBox(height: 18),
          P2FormSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '尺寸',
                  style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in _sizes.entries)
                      ChoiceChip(
                        label: Text(item.value),
                        selected: _size == item.key,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _size = item.key),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '样式',
                  style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in _styles.entries)
                      ChoiceChip(
                        label: Text(item.value),
                        selected: _design == item.key,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _design = item.key),
                      ),
                  ],
                ),
                if (_size == 'list') ...[
                  const SizedBox(height: 10),
                  Text(
                    '显示范围',
                    style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (upcoming, label) in [
                        (false, '今天优先'),
                        (true, '未来 7 天'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _showUpcoming == upcoming,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _showUpcoming = upcoming),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('预览深色'),
                    value: _darkPreview,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _darkPreview = value),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: HomeWidgetPreview(
                    size: _size,
                    dark: _darkPreview,
                    design: _design,
                    upcoming: _size == 'list' && _showUpcoming,
                  ),
                ),
                const SizedBox(height: 16),
                if (_pinSupported)
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _pin(_size),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('尝试快捷添加'),
                  ),
                TextButton.icon(
                  onPressed: _showGuide,
                  icon: const Icon(Icons.help_outline_rounded),
                  label: Text(_guideOpen ? '收起添加步骤' : '查看添加步骤'),
                ),
                if (_guideOpen)
                  Padding(
                    key: _guideKey,
                    padding: const EdgeInsets.only(top: 6),
                    child: const Text(
                      '1. 返回桌面，长按空白处或双指捏合。\n'
                      '2. 打开「小组件」，部分机型需再进「安卓小组件」。\n'
                      '3. 找到「课汐」并选择尺寸，添加后确认课表与样式。',
                      style: TextStyle(height: 1.7),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Same native painter as the launcher, constrained to the approved aspect ratio.
class HomeWidgetPreview extends StatefulWidget {
  const HomeWidgetPreview({
    super.key,
    required this.size,
    required this.dark,
    this.design = 'countdown',
    this.upcoming = false,
  });
  final String size, design;
  final bool dark;
  final bool upcoming;
  @override
  State<HomeWidgetPreview> createState() => _HomeWidgetPreviewState();
}

class _HomeWidgetPreviewState extends State<HomeWidgetPreview>
    with WidgetsBindingObserver {
  late Future<Uint8List?> _preview;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didUpdateWidget(HomeWidgetPreview old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size ||
        old.design != widget.design ||
        old.dark != widget.dark ||
        old.upcoming != widget.upcoming) {
      _load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_load);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _load() {
    _preview = Future<Uint8List?>.sync(() async {
      try {
        return await HomeWidgetBridge.preview(
          widget.size,
          widget.design,
          widget.dark,
          upcoming: widget.upcoming,
        ).timeout(const Duration(seconds: 8));
      } catch (_) {
        return null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final small = widget.size == 'small', wide = widget.size == 'wide';
    final width = small ? 220.0 : 360.0;
    final name = switch (widget.design) {
      'calendar' => '日历留白',
      'agenda' => '课程清单',
      _ => '时间优先',
    };
    return Semantics(
      label:
          '$name，${small
              ? "2 × 2 方形"
              : wide
              ? "4 × 2"
              : "4 × 4 方形"}组件外观示意，示例课程',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final available = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : width;
            final rendered = available.clamp(0.0, width);
            return Align(
              alignment: Alignment.center,
              widthFactor: 1,
              heightFactor: 1,
              child: SizedBox(
                key: Key('widget-preview-${widget.size}'),
                width: rendered,
                height: wide ? rendered * 148 / 310 : rendered,
                child: RepaintBoundary(
                  child: FutureBuilder<Uint8List?>(
                    future: _preview,
                    builder: (context, snapshot) {
                      final bytes = snapshot.data;
                      if (bytes != null && bytes.isNotEmpty) {
                        final reduced = MediaQuery.disableAnimationsOf(context);
                        return AnimatedSwitcher(
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 240),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: animation.drive(
                                    Tween(
                                      begin: const Offset(0, .014),
                                      end: Offset.zero,
                                    ),
                                  ),
                                  child: child,
                                ),
                              ),
                          child: Image.memory(
                            bytes,
                            key: ValueKey(bytes),
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                          ),
                        );
                      }
                      final palette = P2Palette.of(context);
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.inset,
                          borderRadius: BorderRadius.circular(small ? 32 : 24),
                        ),
                        child: Center(
                          child: Text(
                            snapshot.connectionState == ConnectionState.done
                                ? '暂时无法预览'
                                : '正在生成预览…',
                            style: TextStyle(
                              fontSize: 13,
                              color: palette.muted,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
