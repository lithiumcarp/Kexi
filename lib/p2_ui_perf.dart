import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Opt-in profile/debug instrumentation. No timer, persistence or user content.
abstract final class P2UiPerf {
  static const enabled = !kReleaseMode && bool.fromEnvironment('UI_PERF_TRACE');
  static bool _installed = false;
  static final _build = <int>[], _raster = <int>[];
  static int _captures = 0;
  static void install() {
    if (!enabled || _installed) return;
    _installed = true;
    SchedulerBinding.instance.addTimingsCallback((frames) {
      for (final f in frames) {
        _build.add(f.buildDuration.inMicroseconds);
        _raster.add(f.rasterDuration.inMicroseconds);
        if (_build.length >= 120) {
          debugPrint(
            'UI_PERF frames=${_build.length} build=${_summary(_build)} '
            'raster=${_summary(_raster)} captures=$_captures',
          );
          _build.clear();
          _raster.clear();
          _captures = 0;
        }
      }
    });
  }

  static String _summary(List<int> samples) {
    final sorted = [...samples]..sort();
    double p(double fraction) =>
        sorted[((sorted.length - 1) * fraction).round()] / 1000;
    return 'ms[p50=${p(.50).toStringAsFixed(2)},p95=${p(.95).toStringAsFixed(2)},'
        'p99=${p(.99).toStringAsFixed(2)},over16.7=${samples.where((v) => v > 16667).length},'
        'over8.3=${samples.where((v) => v > 8333).length}]';
  }

  static void capture(int width, int height) {
    if (!enabled) return;
    _captures++;
    debugPrint(
      'UI_PERF_CAPTURE ${width}x$height rgbaBytes=${width * height * 4}',
    );
  }
}
