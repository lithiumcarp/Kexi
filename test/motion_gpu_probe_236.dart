// Synthetic release-mode GPU experiment. No database or AI/network client.

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';
import 'package:ruqiclass_p0/p2_motion_snapshot.dart';

void main() => runApp(const MaterialApp(home: _Probe()));

class _Probe extends StatefulWidget {
  const _Probe();
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  bool cached = false, moving = false;
  int round = 0;
  final samples = <List<int>>[];
  void timings(List<FrameTiming> frames) {
    if (moving) {
      for (final f in frames) {
        samples.add([
          f.buildDuration.inMicroseconds,
          f.rasterDuration.inMicroseconds,
        ]);
      }
    }
  }

  Future<void> run() async {
    if (moving) return;
    samples.clear();
    setState(() => moving = true);
    await WidgetsBinding.instance.endOfFrame;
    for (var i = 0; i < 3; i++) {
      await motion.forward(from: 0);
      await motion.reverse();
    }
    final raster = samples.map((s) => s[1]).toList()..sort();
    final build = samples.map((s) => s[0]).toList()..sort();
    debugPrint(
      'MOTION236 ${cached ? "cached" : "live"} $round frames=${samples.length} '
      'build50=${build[build.length ~/ 2]} raster50=${raster[raster.length ~/ 2]} '
      'raster95=${raster[(raster.length * .95).floor()]} rasterMax=${raster.last} '
      'rasterOver16=${raster.where((v) => v > 16667).length}',
    );
    setState(() {
      moving = false;
      round++;
    });
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(timings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(timings);
    motion.dispose();
    super.dispose();
  }

  Widget page(int i) => P2PrimaryPage(
    index: i,
    title: i == 0 ? '今天' : '课表',
    initialOffset: 145,
    onOffset: (_) {},
    child: Column(
      children: [
        P2PrimaryLargeTitle(child: Text(i == 0 ? '今天' : '课表')),
        for (var j = 0; j < 28; j++)
          Container(
            height: 80,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: [
                const Color(0xffe6efff),
                const Color(0xffe8f4ef),
                Colors.white,
              ][j % 3],
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.all(12),
            child: Text(
              'DEMO $j · 示例课程 08:30-09:20',
              style: const TextStyle(fontSize: 17),
            ),
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => P2EffectsScope(
    frostedGlass: true,
    gaussianQuality: GaussianQuality.high,
    child: Scaffold(
      backgroundColor: const Color(0xfff6f8fb),
      body: Column(
        children: [
          Expanded(
            child: AnimatedBuilder(
              animation: motion,
              child: Row(
                children: [
                  for (var i = 0; i < 2; i++)
                    Expanded(
                      child: P2MotionSnapshot(
                        enabled: cached && moving,
                        child: page(i),
                      ),
                    ),
                ],
              ),
              builder: (c, child) => ClipRect(
                child: Transform.translate(
                  offset: Offset(-7.4 * motion.value, 0),
                  child: Transform.scale(
                    scale: 1 - .025 * motion.value,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: moving
                        ? null
                        : () => setState(() => cached = false),
                    child: const Text('LIVE'),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: moving
                        ? null
                        : () => setState(() => cached = true),
                    child: const Text('CACHED'),
                  ),
                ),
                Expanded(
                  child: TextButton(onPressed: run, child: Text('RUN $round')),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
