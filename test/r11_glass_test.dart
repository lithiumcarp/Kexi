// R11 C04 gate: four glass modes, legacy mapping, shader failure fallback,
// manual-off priority. Logic only; real-device refraction/FPS NOT verified.
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_completion_banner.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_device_visual.dart';
import 'package:ruqiclass_p0/r11/glass_mode.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'manual liquid selects high blur without changing the frosted preference',
    () async {
      final c = P2GlassController(
        shaderFilterSupported: true,
        compileShader: () async {},
      );
      addTearDown(c.dispose);
      c.configure(
        requested: GlassMode.liquid,
        quality: GaussianQuality.standard,
      );
      expect(c.effectiveQuality, GaussianQuality.high);
      await settle();
      expect(c.effective, EffectiveGlass.liquid);
      expect(c.effectiveQuality, GaussianQuality.high);
      c.reportShaderFailure('simulated');
      expect(c.effective, EffectiveGlass.frosted);
      expect(c.effectiveQuality, GaussianQuality.high);
      c.configure(
        requested: GlassMode.frosted,
        quality: GaussianQuality.standard,
      );
      expect(c.effectiveQuality, GaussianQuality.standard);
    },
  );

  testWidgets(
    'the in-app offer can be declined once without changing the material',
    (t) async {
      final c = P2GlassController(
        shaderFilterSupported: true,
        compileShader: () async {},
      );
      final ai = AiController();
      addTearDown(ai.dispose);
      Widget host(P2GlassController controller) => MaterialApp(
        home: AiCompletionHost(
          ai: ai,
          onOpen: (_) async {},
          glass: controller,
          child: const Scaffold(),
        ),
      );
      c.configure(requested: GlassMode.auto, advice: VisualPreset.balanced);
      final banner = find.byKey(const Key('glass-performance-banner'));
      await t.pumpWidget(host(c));
      await t.pump();
      final report =
          SchedulerBinding.instance.platformDispatcher.onReportTimings!;
      final slow = FrameTiming(
        vsyncStart: 1000000000,
        buildStart: 1000000000,
        buildFinish: 1000004000,
        rasterStart: 1000004000,
        rasterFinish: 1000044000,
        rasterFinishWallTime: 1000044000,
      );
      c.setBackGesture(true);
      for (var i = 0; i < 4; i++) {
        report(List.filled(90, slow));
      }
      await t.pumpAndSettle();
      expect(banner, findsNothing);
      await t.pumpWidget(const SizedBox());
      c.dispose();

      final active = P2GlassController(
        shaderFilterSupported: true,
        compileShader: () async {},
      );
      active.configure(
        requested: GlassMode.auto,
        advice: VisualPreset.balanced,
      );
      await t.pumpWidget(host(active));
      await t.pump();
      final send =
          SchedulerBinding.instance.platformDispatcher.onReportTimings!;
      for (var i = 0; i < 3; i++) {
        send(List.filled(90, slow));
      }
      await t.pumpAndSettle();
      expect(banner, findsOneWidget);
      expect(find.byIcon(Icons.speed_rounded), findsOneWidget);
      expect(find.text('画面持续卡顿'), findsOneWidget);
      await t.tap(find.text('保持当前'));
      await t.pumpAndSettle();
      expect(banner, findsNothing);
      expect(active.effective, EffectiveGlass.liquid);
      for (var i = 0; i < 3; i++) {
        send(List.filled(90, slow));
      }
      await t.pump();
      expect(banner, findsNothing);
      await t.pumpWidget(const SizedBox());
      active.dispose();
    },
  );

  test('legacy preference records map to the four modes; explicit choice wins', () {
    Map<String, dynamic> legacy(bool frosted, bool liquid) => {
      'nickname': '',
      'avatar': 0,
      'appearance': 'system',
      'reduceMotion': false,
      'frostedGlass': frosted,
      'liquidGlass': liquid,
      'backgroundSeed': 0xFF527FAE,
    };
    expect(
      LocalPreferences.fromJson(legacy(false, true)).glassMode,
      GlassMode.off,
    );
    expect(
      LocalPreferences.fromJson(legacy(true, false)).glassMode,
      GlassMode.frosted,
    );
    expect(
      LocalPreferences.fromJson(legacy(true, true)).glassMode,
      GlassMode.auto,
    );
    // Untouched old default colour moves to A2 warm stone; a picked one stays.
    expect(
      LocalPreferences.fromJson(legacy(true, true)).backgroundSeed,
      p2A2StoneSeed,
    );
    expect(
      LocalPreferences.fromJson({
        ...legacy(true, true),
        'backgroundSeed': 0xFF789D8B,
      }).backgroundSeed,
      0xFF789D8B,
    );
    final saved = const LocalPreferences().copyWith(
      glassMode: GlassMode.liquid,
    );
    final round = LocalPreferences.fromJson(
      Map<String, dynamic>.from(saved.toJson()),
    );
    expect(
      (round.glassMode, round.frostedGlass, round.liquidGlass),
      (GlassMode.liquid, true, true),
    );
    expect(
      round.backgroundSeed,
      saved.backgroundSeed,
      reason: 'R11 records are not re-migrated',
    );
    // Old settings pages writing the legacy pair keep one source of truth.
    final off = saved.copyWith(frostedGlass: false);
    expect((off.glassMode, off.liquidGlass), (GlassMode.off, true));
    // Re-enabling via the legacy toggle resumes adaptive (auto) mode.
    expect(off.copyWith(frostedGlass: true).glassMode, GlassMode.auto);
    expect(VisualPreset.minimal.apply(saved).glassMode, GlassMode.off);
    expect(VisualPreset.light.apply(saved).glassMode, GlassMode.frosted);
  });

  test('off is absolute; frosted never uses the shader; liquid needs a compiled shader', () async {
    final c = P2GlassController(
      shaderFilterSupported: true,
      compileShader: () async {},
      sampleFrames: false,
    );
    c.configure(requested: GlassMode.off);
    expect(
      (c.effective, c.frostedEnabled, c.liquidEnabled),
      (EffectiveGlass.off, false, false),
    );
    c.configure(requested: GlassMode.frosted);
    expect(c.effective, EffectiveGlass.frosted);
    c.configure(requested: GlassMode.liquid);
    expect(
      c.effective,
      EffectiveGlass.frosted,
      reason: 'until the shader compiles',
    );
    await settle();
    expect(c.effective, EffectiveGlass.liquid);
    // Accessibility intent (high contrast / reduce transparency) beats liquid.
    c.configure(requested: GlassMode.liquid, reduceTransparency: true);
    expect(c.effective, EffectiveGlass.off);
    c.dispose();
  });

  test(
    'shader init failure falls back to frosted and reports why; no crash',
    () async {
      final c = P2GlassController(
        shaderFilterSupported: true,
        compileShader: () async => throw Exception('GPU compile failed'),
        sampleFrames: false,
      );
      c.configure(requested: GlassMode.liquid);
      await settle();
      expect(c.effective, EffectiveGlass.frosted);
      expect(c.fallbackReason, contains('初始化失败'));
      expect(c.statusLabel, '当前使用普通毛玻璃');
      final unsupported = P2GlassController(
        shaderFilterSupported: false,
        compileShader: () async {},
        sampleFrames: false,
      );
      unsupported.configure(
        requested: GlassMode.auto,
        advice: VisualPreset.refined,
      );
      expect(unsupported.effective, EffectiveGlass.frosted);
      c.dispose();
      unsupported.dispose();
    },
  );

  test(
    'auto: device advice only sets the start; unknown devices start frosted',
    () async {
      final c = P2GlassController(
        shaderFilterSupported: true,
        compileShader: () async {},
        sampleFrames: false,
      );
      c.configure(requested: GlassMode.auto);
      await settle();
      expect(c.effective, EffectiveGlass.frosted);
      c.configure(requested: GlassMode.auto, advice: VisualPreset.refined);
      expect(c.effective, EffectiveGlass.liquid);
      c.configure(requested: GlassMode.auto, advice: VisualPreset.minimal);
      expect(c.effective, EffectiveGlass.off);
      c.reportShaderFailure('simulated');
      c.configure(requested: GlassMode.auto, advice: VisualPreset.refined);
      expect(c.effective, EffectiveGlass.frosted);
      c.dispose();
    },
  );

  test('frame window verdicts use the display budget', () {
    FrameTiming frame(int build, int raster) => FrameTiming(
      vsyncStart: 0,
      buildStart: 0,
      buildFinish: build,
      rasterStart: build,
      rasterFinish: build + raster,
      rasterFinishWallTime: build + raster,
    );
    const budget = Duration(microseconds: 16667);
    expect(
      evaluateWindow([for (var i = 0; i < 90; i++) frame(4000, 6000)], budget),
      FrameVerdict.good,
    );
    expect(
      evaluateWindow([
        for (var i = 0; i < 90; i++) frame(4000, i % 3 == 0 ? 30000 : 9000),
      ], budget),
      FrameVerdict.slow,
    );
    expect(evaluateWindow([frame(1, 1)], budget), FrameVerdict.neutral);
  });

  test('auto suggests standard frost only after sustained load and waits for confirmation', () async {
    final c = P2GlassController(
      shaderFilterSupported: true,
      compileShader: () async {},
    );
    addTearDown(c.dispose);
    c.configure(requested: GlassMode.auto, advice: VisualPreset.refined);
    await settle();
    expect(c.effective, EffectiveGlass.liquid);
    expect(c.effectiveQuality, GaussianQuality.high);
    final report =
        SchedulerBinding.instance.platformDispatcher.onReportTimings!;
    final slow = List.generate(90, (i) {
      final start = 16667 * i;
      return FrameTiming(
        vsyncStart: start,
        buildStart: start,
        buildFinish: start + 4000,
        rasterStart: start + 4000,
        rasterFinish: start + 44000,
        rasterFinishWallTime: start + 44000,
      );
    });
    report(slow);
    report(slow);
    expect(c.suggestStandardFrosted, isFalse);
    report(slow);
    expect(c.suggestStandardFrosted, isTrue);
    expect(c.effective, EffectiveGlass.liquid);
    c.resolvePerformanceSuggestion(switchToLower: true);
    expect(
      (c.requested, c.effective, c.effectiveQuality),
      (GlassMode.auto, EffectiveGlass.frosted, GaussianQuality.standard),
    );
    for (var i = 0; i < 5; i++) {
      report(slow);
    }
    expect(c.suggestStandardFrosted, isFalse);
    c.configure(requested: GlassMode.frosted, quality: GaussianQuality.high);
    expect(c.effectiveQuality, GaussianQuality.high);
  });

  test(
    'manual liquid requires sustained raster overload to downgrade',
    () async {
      final controller = P2GlassController(
        shaderFilterSupported: true,
        compileShader: () async {},
      );
      addTearDown(controller.dispose);
      controller.configure(requested: GlassMode.liquid);
      await settle();
      final report =
          SchedulerBinding.instance.platformDispatcher.onReportTimings!;
      void window({required int build, required int raster}) {
        final frame = FrameTiming(
          vsyncStart: 0,
          buildStart: 0,
          buildFinish: build,
          rasterStart: build,
          rasterFinish: build + raster,
          rasterFinishWallTime: build + raster,
        );
        report(List.filled(90, frame));
      }

      for (var i = 0; i < 3; i++) {
        window(build: 35000, raster: 5000);
      }
      expect(controller.effective, EffectiveGlass.liquid);
      for (var i = 0; i < 2; i++) {
        window(build: 5000, raster: 35000);
        expect(controller.effective, EffectiveGlass.liquid);
      }
      window(build: 5000, raster: 35000);
      expect(controller.effective, EffectiveGlass.frosted);
    },
  );
}
