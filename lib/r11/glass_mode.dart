import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../local_preferences.dart';
import '../p2_device_visual.dart';

/// What the renderer actually uses. Never stored; derived every session.
enum EffectiveGlass { off, frosted, liquid }

/// Resolve the material and header blur from the selected mode.
/// Auto makes one initial choice and offers a lower tier on sustained load.
///
/// Inputs: requested [GlassMode]; `ImageFilter.isShaderFilterSupported`;
/// one-time shader compile result; reduce-motion / high-contrast intent;
/// device advice (a suggestion only, never proof of GPU speed); and a short
/// rolling FrameTiming window. Thresholds below are conservative engineering
/// defaults, NOT values measured on a real device (none was available).
class P2GlassController extends ChangeNotifier {
  P2GlassController({
    bool? shaderFilterSupported,
    Future<void> Function()? compileShader,
    this.sampleFrames = true,
  }) : _shaderFilterSupported =
           shaderFilterSupported ?? ui.ImageFilter.isShaderFilterSupported,
       _compileShader = compileShader ?? _defaultCompile;

  static Future<void> _defaultCompile() async {
    final program = await ui.FragmentProgram.fromAsset(
      'shaders/liquid_glass.frag',
    );
    program.fragmentShader().dispose();
  }

  final bool _shaderFilterSupported;
  final Future<void> Function() _compileShader;
  final bool sampleFrames;

  GlassMode _requested = GlassMode.auto;
  GaussianQuality _manualQuality = GaussianQuality.standard;
  GaussianQuality _effectiveQuality = GaussianQuality.standard;
  bool _reduceTransparency = false;
  VisualPreset? _advice;
  bool _adviceReady = true;
  bool? _shaderOk; // null = not probed yet
  String? _shaderError;
  EffectiveGlass _effective = EffectiveGlass.frosted;
  String _reason = '启动中，先用毛玻璃';
  bool _manualDowngraded = false;
  bool _autoUpgraded = false;
  bool _autoLowered = false;
  bool _autoPromptUsed = false;
  bool _suggestStandardFrosted = false;
  int _probeWindows = 0;
  int _goodWindows = 0;
  int _slowWindows = 0;
  final _window = <FrameTiming>[];
  bool _listening = false;
  bool _foreground = true, _backGesture = false, _disposed = false;
  final _clock = Stopwatch()..start();
  Duration _ignoreUntil = Duration.zero;
  int _discardBefore = 0, _lastFrame = 0;
  Duration _budget = const Duration(microseconds: 16667);

  GlassMode get requested => _requested;
  EffectiveGlass get effective => _effective;
  GaussianQuality get effectiveQuality => _effectiveQuality;
  bool get suggestStandardFrosted => _suggestStandardFrosted;
  String get fallbackReason => _reason;
  bool get shaderAvailable => _shaderFilterSupported && _shaderOk == true;

  /// Legacy flags fed to P2EffectsScope; every glass widget reads these.
  bool get frostedEnabled => _effective != EffectiveGlass.off;
  bool get liquidEnabled => _effective == EffectiveGlass.liquid;

  String get statusLabel => switch (_effective) {
    EffectiveGlass.off => '实色（无玻璃滤镜）',
    EffectiveGlass.frosted =>
      _requested == GlassMode.liquid
          ? '当前使用普通毛玻璃'
          : _requested == GlassMode.auto
          ? (_effectiveQuality == GaussianQuality.high ? '高质量毛玻璃' : '标准毛玻璃')
          : '毛玻璃',
    EffectiveGlass.liquid => 'Liquid Glass 折射',
  };

  void configure({
    required GlassMode requested,
    GaussianQuality quality = GaussianQuality.standard,
    bool reduceTransparency = false,
    VisualPreset? advice,
    bool adviceReady = true,
    double refreshRate = 60,
  }) {
    final modeChanged = requested != _requested;
    final clearSuggestion =
        _suggestStandardFrosted && (modeChanged || reduceTransparency);
    if (clearSuggestion) _suggestStandardFrosted = false;
    _requested = requested;
    _manualQuality = quality;
    _reduceTransparency = reduceTransparency;
    _advice = advice;
    _adviceReady = adviceReady;
    if (refreshRate >= 30 && refreshRate <= 240) {
      _budget = Duration(microseconds: (1e6 / refreshRate).round());
    }
    if (modeChanged) {
      _manualDowngraded = false;
      _probeWindows = 0;
      _autoUpgraded = false;
      _resetSamples();
    }
    _recompute(forceNotify: clearSuggestion);
    _probeIfNeeded(); // idempotent: runs once per session
  }

  void _probeIfNeeded() {
    final wantsLiquid =
        _requested == GlassMode.liquid || _requested == GlassMode.auto;
    if (!wantsLiquid || _shaderOk != null || !_shaderFilterSupported) return;
    _shaderOk = false; // in flight; treated as unavailable until success
    unawaited(() async {
      try {
        await _compileShader();
        _shaderOk = true;
        _shaderError = null;
      } catch (error) {
        _shaderOk = false;
        _shaderError = '$error';
      }
      if (!_disposed) _recompute();
    }());
  }

  /// Test/diagnostic hook: simulate a shader initialisation failure.
  @visibleForTesting
  void reportShaderFailure(String reason) {
    _shaderOk = false;
    _shaderError = reason;
    _recompute();
  }

  void _recompute({bool forceNotify = false}) {
    final (next, reason) = _decide();
    final quality = switch (_requested) {
      GlassMode.liquid => GaussianQuality.high,
      GlassMode.auto =>
        next == EffectiveGlass.liquid && _advice == VisualPreset.refined
            ? GaussianQuality.high
            : GaussianQuality.standard,
      _ => _manualQuality,
    };
    final canStillLower =
        next == EffectiveGlass.liquid || quality == GaussianQuality.high;
    final clearSuggestion = _suggestStandardFrosted && !canStillLower;
    if (clearSuggestion) _suggestStandardFrosted = false;
    if (next != _effective ||
        reason != _reason ||
        quality != _effectiveQuality ||
        forceNotify ||
        clearSuggestion) {
      _effective = next;
      _reason = reason;
      _effectiveQuality = quality;
      debugPrint(
        'GlassMode requested=${_requested.name} effective=${next.name} '
        'fallbackReason=$reason',
      );
      notifyListeners();
    }
    _updateSampling();
  }

  (EffectiveGlass, String) _decide() {
    // Manual off has the highest priority, then accessibility intent.
    if (_requested == GlassMode.off) return (EffectiveGlass.off, '用户已关闭');
    if (_reduceTransparency) {
      return (EffectiveGlass.off, '系统要求降低透明度/高对比度');
    }
    if (_requested == GlassMode.frosted) {
      return (EffectiveGlass.frosted, '用户选择毛玻璃');
    }
    if (_requested == GlassMode.auto && _advice == VisualPreset.minimal) {
      return (EffectiveGlass.off, '设备建议最简材质');
    }
    if (_requested == GlassMode.auto && _autoLowered) {
      return (EffectiveGlass.frosted, '本次使用已确认切换至标准毛玻璃');
    }
    if (!_shaderFilterSupported) {
      return (EffectiveGlass.frosted, '当前渲染器不支持着色器滤镜');
    }
    if (_shaderOk != true) {
      return (
        EffectiveGlass.frosted,
        _shaderError == null ? '折射着色器准备中' : '折射着色器初始化失败',
      );
    }
    if (_manualDowngraded) {
      return (EffectiveGlass.frosted, '帧耗时偏高，已自动降级（本次使用期间保持）');
    }
    if (_requested == GlassMode.liquid) {
      return (EffectiveGlass.liquid, '用户选择 Liquid Glass');
    }
    if (_autoUpgraded) {
      return (EffectiveGlass.liquid, '初始帧耗时稳定，已选择 Liquid Glass');
    }
    return switch (_advice) {
      VisualPreset.refined ||
      VisualPreset.balanced => (EffectiveGlass.liquid, '芯片推荐较高档位，折射着色器可用'),
      _ => (EffectiveGlass.frosted, '使用标准毛玻璃'),
    };
  }

  void resolvePerformanceSuggestion({required bool switchToLower}) {
    if (!_suggestStandardFrosted) return;
    _suggestStandardFrosted = false;
    _autoLowered = switchToLower;
    _recompute(forceNotify: true);
  }

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    pauseForMotion(const Duration(seconds: 1));
    _updateSampling();
  }

  void setBackGesture(bool active) {
    _backGesture = active;
    pauseForMotion();
  }

  void pauseForMotion([Duration duration = const Duration(milliseconds: 800)]) {
    if (_requested != GlassMode.auto) return;
    final until = _clock.elapsed + duration;
    if (until > _ignoreUntil) _ignoreUntil = until;
    final lastVsync = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (lastVsync > Duration.zero) {
      final cutoff = (lastVsync + duration).inMicroseconds;
      if (cutoff > _discardBefore) _discardBefore = cutoff;
    }
    _resetSamples();
  }

  void _resetSamples() {
    _window.clear();
    _goodWindows = _slowWindows = _lastFrame = 0;
  }

  bool get _mayProbe =>
      _adviceReady && _advice == null && _probeWindows < 4 && !_autoUpgraded;
  bool get _canLower =>
      _effective == EffectiveGlass.liquid ||
      _effectiveQuality == GaussianQuality.high;

  void _updateSampling() {
    final want =
        sampleFrames &&
        _foreground &&
        shaderAvailable &&
        !_reduceTransparency &&
        (_requested == GlassMode.liquid && !_manualDowngraded ||
            _requested == GlassMode.auto &&
                !_autoPromptUsed &&
                (_mayProbe || _canLower));
    if (want && !_listening) {
      SchedulerBinding.instance.addTimingsCallback(_onTimings);
      _listening = true;
    } else if (!want && _listening) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      _listening = false;
      _resetSamples();
    }
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!_listening) return;
    final manual = _requested == GlassMode.liquid;
    if (!manual && (_backGesture || _clock.elapsed < _ignoreUntil)) return;
    for (final frame in timings) {
      if (!_listening) break;
      if (!manual) {
        final stamp = frame.timestampInMicroseconds(ui.FramePhase.vsyncStart);
        if (_discardBefore > 0 && stamp < _discardBefore) continue;
        if (_lastFrame > 0 && stamp - _lastFrame > 350000) _resetSamples();
        _lastFrame = stamp;
      }
      _window.add(frame);
      if (_window.length >= 90) _finishWindow(manual);
    }
  }

  void _finishWindow(bool manual) {
    final verdict = evaluateWindow(_window, _budget, rasterOnly: manual);
    _window.clear();
    if (manual || _canLower) {
      _slowWindows = verdict == FrameVerdict.slow ? _slowWindows + 1 : 0;
      if (_slowWindows < 3) return;
      if (manual) {
        _manualDowngraded = true;
      } else {
        _autoPromptUsed = true;
        _suggestStandardFrosted = true;
      }
      _recompute(forceNotify: !manual);
    } else if (_mayProbe) {
      _probeWindows++;
      _goodWindows = verdict == FrameVerdict.good ? _goodWindows + 1 : 0;
      _autoUpgraded = _goodWindows >= 3;
      _recompute();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_listening) SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }
}

enum FrameVerdict { good, neutral, slow }

/// P95 of frame cost against the display budget. Auto checks build and
/// raster; manual glass checks raster only. Ignore the single worst frame.
FrameVerdict evaluateWindow(
  List<FrameTiming> frames,
  Duration budget, {
  bool rasterOnly = false,
}) {
  if (frames.length < 30) return FrameVerdict.neutral;
  final costs =
      frames
          .map(
            (f) => !rasterOnly && f.buildDuration > f.rasterDuration
                ? f.buildDuration
                : f.rasterDuration,
          )
          .map((d) => d.inMicroseconds)
          .toList()
        ..sort();
  costs.removeLast();
  final p95 = costs[(costs.length * .95).floor().clamp(0, costs.length - 1)];
  final over = costs.where((c) => c > budget.inMicroseconds).length;
  if (p95 > budget.inMicroseconds * 1.5 || over > costs.length * .2) {
    return FrameVerdict.slow;
  }
  if (p95 < budget.inMicroseconds * .8 && over <= costs.length * .03) {
    return FrameVerdict.good;
  }
  return FrameVerdict.neutral;
}
