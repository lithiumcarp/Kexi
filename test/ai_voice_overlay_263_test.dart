import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_voice_controller.dart';
import 'package:ruqiclass_p0/ai/ai_voice_overlay.dart';

import 'ai_voice_263_test.dart' show FakeCapture, FakeTransport;

void main() {
  testWidgets(
    'minimal voice layer fits narrow large text in light and dark themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final capture = FakeCapture(), transport = FakeTransport();
      final voice = AiVoiceController(
        capture: capture,
        transportFactory: () => transport,
        loadKey: () async => 'test',
        onSubmit: (_, _) async {},
      );
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(1.8),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: Stack(
                  children: [AiVoiceOverlay(voice: voice, onOpen: () {})],
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() async {
          await voice.begin();
        });
        capture.audio();
        await tester.pump();
        expect(find.text('松手发送 · 上滑取消 · 最长 30 秒'), findsOneWidget);
        expect(tester.takeException(), isNull);
        voice.move(-100);
        await tester.pump();
        expect(find.text('松手取消'), findsOneWidget);
        await tester.runAsync(() async {
          await voice.cancel();
        });
        await tester.pump();
      }
      await tester.runAsync(() async {
        voice.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
