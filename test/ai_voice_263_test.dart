import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_voice_controller.dart';
import 'package:ruqiclass_p0/ai/ai_voice_transport.dart';

class FakeCapture implements AiVoiceCapture {
  final stream = StreamController<AiVoiceCaptureEvent>.broadcast(sync: true);
  AiVoicePermission permissionResult = const AiVoicePermission(true, false);
  int starts = 0, stops = 0, cancels = 0;
  String? session;
  @override
  Stream<AiVoiceCaptureEvent> get events => stream.stream;
  @override
  Future<AiVoicePermission> permission() async => permissionResult;
  @override
  Future<void> start(String id) async {
    starts++;
    session = id;
  }

  @override
  Future<void> stop(String id) async {
    stops++;
  }

  @override
  Future<void> cancel(String id) async {
    cancels++;
  }

  void audio() => stream.add(
    AiVoiceCaptureEvent(session!, 'audio', bytes: Uint8List(3200), level: .4),
  );
  void limit() => stream.add(AiVoiceCaptureEvent(session!, 'limit'));
  @override
  Future<void> dispose() => stream.close();
}

class FakeTransport implements AiVoiceTransport {
  final stream = StreamController<AiAsrEvent>.broadcast(sync: true);
  int frames = 0, finishes = 0;
  String finalText = '明天上午有什么课？';
  Completer<void>? startGate;
  bool fail = false;
  bool failOnFrame = false;
  @override
  Stream<AiAsrEvent> get events => stream.stream;
  @override
  Future<void> start(String key) async {
    if (startGate != null) await startGate!.future;
  }

  @override
  void add(Uint8List data) {
    if (failOnFrame) throw const AiVoiceException('语音连接已中断');
    frames++;
  }

  @override
  Future<void> finish() async {
    finishes++;
    if (fail) throw const AiVoiceException('识别连接已中断，请重试。');
    if (finalText.isNotEmpty) {
      stream.add(AiAsrEvent(sentenceId: 1, text: finalText, isFinal: true));
    }
  }

  @override
  Future<void> close() async {}
}

void main() {
  late FakeCapture capture;
  late FakeTransport transport;
  late AiVoiceController voice;
  late List<String> sent;
  setUp(() {
    capture = FakeCapture();
    transport = FakeTransport();
    sent = [];
    voice = AiVoiceController(
      capture: capture,
      transportFactory: () => transport,
      loadKey: () async => 'test-key',
      onSubmit: (text, _) async => sent.add(text),
    );
  });
  tearDown(() {
    voice.dispose();
  });

  test('interim text is preview only; release submits final once', () async {
    await voice.begin();
    capture.audio();
    transport.stream.add(
      const AiAsrEvent(sentenceId: 1, text: '明天', isFinal: false),
    );
    expect(voice.transcript, '明天');
    expect(sent, isEmpty);
    await voice.release();
    await voice.release();
    expect(sent, ['明天上午有什么课？']);
    expect(transport.finishes, 1);
    expect(capture.stops, 1);
  });

  test('upward cancellation never invokes AI or finish', () async {
    await voice.begin();
    capture.audio();
    voice.move(-90);
    expect(voice.cancelArmed, isTrue);
    await voice.release();
    expect(sent, isEmpty);
    expect(transport.finishes, 0);
    expect(capture.cancels, 1);
  });

  test('moving back from cancel zone resumes release intent', () async {
    await voice.begin();
    capture.audio();
    voice.move(-90);
    voice.move(-10);
    await voice.release();
    expect(sent, hasLength(1));
  });

  test('new microphone permission requires a new hold', () async {
    capture.permissionResult = const AiVoicePermission(true, true);
    await voice.begin();
    expect(capture.starts, 0);
    expect(sent, isEmpty);
    expect(voice.message, contains('重新长按'));
  });

  test(
    'release before connection ready never starts recording later',
    () async {
      transport.startGate = Completer<void>();
      final starting = voice.begin();
      await Future<void>.delayed(Duration.zero);
      await voice.release();
      transport.startGate!.complete();
      await starting;
      expect(capture.starts, 0);
      expect(sent, isEmpty);
    },
  );

  test('background interruption discards partial text', () async {
    await voice.begin();
    capture.audio();
    transport.stream.add(
      const AiAsrEvent(sentenceId: 1, text: '删除课程', isFinal: false),
    );
    await voice.cancel();
    await voice.release();
    expect(sent, isEmpty);
    expect(transport.finishes, 0);
  });

  test('recognition failure or empty final never submits interim', () async {
    await voice.begin();
    capture.audio();
    transport.stream.add(
      const AiAsrEvent(sentenceId: 1, text: '部分文字', isFinal: false),
    );
    transport.fail = true;
    await voice.release();
    expect(sent, isEmpty);
    expect(voice.phase, AiVoicePhase.error);
  });

  test('empty final is not submitted', () async {
    await voice.begin();
    capture.audio();
    transport.finalText = '';
    await voice.release();
    expect(sent, isEmpty);
    expect(voice.phase, AiVoicePhase.error);
  });

  test('30 second cap finalizes exactly once even with later release', () async {
    final submitted = Completer<void>();
    voice.addListener(() {
      if (voice.phase == AiVoicePhase.submitted && !submitted.isCompleted) {
        submitted.complete();
      }
    });
    await voice.begin();
    capture.audio();
    await Future<void>.delayed(const Duration(seconds: 29));
    expect(transport.finishes, 0);
    await submitted.future.timeout(const Duration(seconds: 4));
    await voice.release();
    expect(transport.finishes, 1);
    expect(
      sent,
      hasLength(1),
      reason:
          '${voice.phase} / ${voice.message} / ${voice.transcript} / stops=${capture.stops},cancels=${capture.cancels}',
    );
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('native cap and release race do not duplicate send', () async {
    await voice.begin();
    capture.audio();
    capture.limit();
    await voice.release();
    await Future<void>.delayed(Duration.zero);
    expect(transport.finishes, 1);
    expect(sent, hasLength(1));
  });

  test('native cap while cancel armed cancels', () async {
    await voice.begin();
    capture.audio();
    voice.move(-90);
    capture.limit();
    await Future<void>.delayed(Duration.zero);
    expect(sent, isEmpty);
    expect(transport.finishes, 0);
  });

  test('a network failure during an audio callback reports an error without submitting', () async {
    await voice.begin();
    transport.failOnFrame = true;
    capture.audio();
    await Future<void>.delayed(Duration.zero);
    expect(voice.phase, AiVoicePhase.error);
    expect(sent, isEmpty);
  });

  test('cancelling during asynchronous context preparation blocks final submission', () async {
    voice.dispose();
    capture = FakeCapture();
    transport = FakeTransport();
    final gate = Completer<void>(), entered = Completer<void>();
    voice = AiVoiceController(
      capture: capture,
      transportFactory: () => transport,
      loadKey: () async => 'test',
      onSubmit: (text, isCurrent) async {
        entered.complete();
        await gate.future;
        if (isCurrent()) sent.add(text);
      },
    );
    await voice.begin();
    capture.audio();
    final finishing = voice.release();
    await entered.future;
    await voice.cancel();
    gate.complete();
    await finishing;
    expect(sent, isEmpty);
  });
}
