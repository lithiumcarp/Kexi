// Diagnostic entry only; normal APK always uses lib/main.dart.
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/scheduler.dart';
import 'package:ruqiclass_p0/main.dart' as application;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const label = String.fromEnvironment('PERF_LABEL', defaultValue: 'unknown');
  SchedulerBinding.instance.addTimingsCallback((List<ui.FrameTiming> frames) {
    for (final f in frames) {
      // One short record avoids Android logcat's long-line truncation.
      debugPrint(
        'FRAMEPROBE $label ${f.timestampInMicroseconds(ui.FramePhase.vsyncStart)} ${f.buildDuration.inMicroseconds} ${f.rasterDuration.inMicroseconds} ${f.totalSpan.inMicroseconds}',
      );
    }
  });
  application.main();
}
