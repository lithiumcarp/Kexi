import 'dart:async';

import 'package:flutter/services.dart';

import 'ai_voice_controller.dart';
import 'ai_voice_transport.dart';

/// R13: the phone's own speech recognizer, used when no 百炼 key is set.
/// One native recognizer is both the "capture" and the "transport": the
/// controller drives it through the same press-hold-release flow, and text
/// arrives as transport events. No audio bytes cross into Dart.
class SystemSpeechVoice implements AiVoiceCapture {
  SystemSpeechVoice() {
    _channel.setMethodCallHandler((call) async {
      if (_disposed || call.method != 'event' || call.arguments is! Map) {
        return;
      }
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final session = args['session'] as String? ?? '';
      final type = args['type'] as String? ?? '';
      switch (type) {
        case 'level':
          _events.add(
            AiVoiceCaptureEvent(
              session,
              'level',
              level: (args['level'] as num?)?.toDouble() ?? 0,
            ),
          );
        case 'partial' || 'final':
          _transport?._text(
            args['text'] as String? ?? '',
            isFinal: type == 'final',
          );
        case 'error':
          _transport?._fail(args['message'] as String? ?? '系统语音识别暂不可用，请稍后重试。');
          _events.add(AiVoiceCaptureEvent(session, 'error'));
        case 'interrupted':
          _events.add(AiVoiceCaptureEvent(session, 'interrupted'));
      }
    });
  }

  static const _channel = MethodChannel('app.ruqiclass.carp/system-speech');
  final _events = StreamController<AiVoiceCaptureEvent>.broadcast(sync: true);
  _SystemSpeechTransport? _transport;
  bool _disposed = false;

  static Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return false;
    }
  }

  AiVoiceTransport transport() => _transport = _SystemSpeechTransport();

  @override
  Stream<AiVoiceCaptureEvent> get events => _events.stream;

  /// Permission is the same RECORD_AUDIO grant; the controller asks the
  /// primary capture first, so this is never the one that prompts.
  @override
  Future<AiVoicePermission> permission() async =>
      const AiVoicePermission(true, false);

  @override
  Future<void> start(String session) async {
    try {
      await _channel.invokeMethod('start', {'session': session});
    } on PlatformException catch (e) {
      throw AiVoiceException(e.message ?? '系统语音识别暂不可用，请稍后重试。');
    }
  }

  @override
  Future<void> stop(String session) =>
      _channel.invokeMethod('stop', {'session': session});

  @override
  Future<void> cancel(String session) =>
      _channel.invokeMethod('cancel', {'session': session});

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _channel.setMethodCallHandler(null);
    await _events.close();
  }
}

class _SystemSpeechTransport implements AiVoiceTransport {
  final _events = StreamController<AiAsrEvent>.broadcast(sync: true);
  _SystemSpeechTransport() {
    // An error nobody awaits (cancelled before finish) must not escape.
    _final.future.catchError((_) {});
  }
  final _final = Completer<void>();

  void _text(String text, {required bool isFinal}) {
    if (_events.isClosed) return;
    _events.add(AiAsrEvent(sentenceId: 1, text: text, isFinal: isFinal));
    if (isFinal && !_final.isCompleted) _final.complete();
  }

  void _fail(String message) {
    if (!_final.isCompleted) _final.completeError(AiVoiceException(message));
  }

  @override
  Stream<AiAsrEvent> get events => _events.stream;
  @override
  Future<void> start(String key) async {}
  @override
  void add(Uint8List data) {}
  @override
  Future<void> finish() => _final.future.timeout(
    const Duration(seconds: 5),
    onTimeout: () => throw const AiVoiceException('没有识别到清晰语音，请再说一次。'),
  );
  @override
  Future<void> close() async {
    if (!_final.isCompleted) _final.complete();
    await _events.close();
  }
}
