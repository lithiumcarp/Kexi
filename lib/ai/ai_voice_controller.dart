import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ai_voice_transport.dart';

enum AiVoicePhase {
  idle,
  preparing,
  listening,
  finalizing,
  submitted,
  cancelled,
  error,
}

class AiVoicePermission {
  const AiVoicePermission(this.granted, this.prompted);
  final bool granted, prompted;
}

class AiVoiceCaptureEvent {
  const AiVoiceCaptureEvent(
    this.session,
    this.type, {
    this.bytes,
    this.level = 0,
  });
  final String session, type;
  final Uint8List? bytes;
  final double level;
}

abstract interface class AiVoiceCapture {
  Stream<AiVoiceCaptureEvent> get events;
  Future<AiVoicePermission> permission();
  Future<void> start(String session);
  Future<void> stop(String session);
  Future<void> cancel(String session);
  Future<void> dispose();
}

class NativeAiVoiceCapture implements AiVoiceCapture {
  static const channel = MethodChannel('app.ruqiclass.carp/ai-voice-capture');
  final _events = StreamController<AiVoiceCaptureEvent>.broadcast(sync: true);
  bool _disposed = false;
  NativeAiVoiceCapture() {
    channel.setMethodCallHandler((call) async {
      if (_disposed || call.method != 'event' || call.arguments is! Map) return;
      final args = Map<String, dynamic>.from(call.arguments as Map);
      _events.add(
        AiVoiceCaptureEvent(
          args['session'] as String? ?? '',
          args['type'] as String? ?? '',
          bytes: args['bytes'] as Uint8List?,
          level: (args['level'] as num?)?.toDouble() ?? 0,
        ),
      );
    });
  }
  @override
  Stream<AiVoiceCaptureEvent> get events => _events.stream;
  @override
  Future<AiVoicePermission> permission() async {
    final result =
        await channel.invokeMapMethod<String, dynamic>('permission') ??
        const {};
    return AiVoicePermission(
      result['granted'] == true,
      result['prompted'] == true,
    );
  }

  @override
  Future<void> start(String session) =>
      channel.invokeMethod('start', {'session': session});
  @override
  Future<void> stop(String session) =>
      channel.invokeMethod('stop', {'session': session});
  @override
  Future<void> cancel(String session) =>
      channel.invokeMethod('cancel', {'session': session});
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    channel.setMethodCallHandler(null);
    await _events.close();
  }
}

class AiVoiceController extends ChangeNotifier {
  AiVoiceController({
    required AiVoiceCapture capture,
    required this.transportFactory,
    required this.loadKey,
    required this.onSubmit,
    this.onReady,
    this.onUsage,
    this.systemCapture,
    this.systemTransport,
    // Public injection name is intentional; the recorder remains encapsulated.
    // ignore: prefer_initializing_formals
  }) : _capture = capture;
  final AiVoiceCapture _capture;

  /// R13: the phone's own recognizer, used when [loadKey] returns empty.
  final AiVoiceCapture? systemCapture;
  final AiVoiceTransport Function()? systemTransport;
  bool _system = false;
  AiVoiceCapture get _cap => _system ? systemCapture! : _capture;
  final AiVoiceTransport Function() transportFactory;
  final Future<String> Function() loadKey;
  final Future<void> Function(String, bool Function() isCurrent) onSubmit;
  final VoidCallback? onReady;
  final Future<void> Function(int input, int output, int milliseconds)? onUsage;
  AiVoicePhase phase = AiVoicePhase.idle;
  String message = '', transcript = '';
  bool cancelArmed = false;
  double level = 0;
  int remainingSeconds = 30;
  bool get visible => phase != AiVoicePhase.idle;
  bool get active =>
      phase == AiVoicePhase.preparing ||
      phase == AiVoicePhase.listening ||
      phase == AiVoicePhase.finalizing;
  bool _disposed = false, _held = false, _acceptAudio = false;
  int _generation = 0, _frames = 0, _input = 0, _output = 0;
  final _recordingClock = Stopwatch();
  String _session = '';
  final _finals = <int, String>{};
  final _partials = <int, String>{};
  AiVoiceTransport? _transport;
  StreamSubscription<AiVoiceCaptureEvent>? _captureSub;
  StreamSubscription<AiAsrEvent>? _asrSub;
  Timer? _deadline, _pulse, _hide;
  Future<void>? _releasing;
  bool _current(int generation) => !_disposed && _generation == generation;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> begin() async {
    if (_disposed || active) return;
    final generation = ++_generation;
    _hide?.cancel();
    _releasing = null;
    _held = true;
    cancelArmed = false;
    transcript = '';
    level = 0;
    remainingSeconds = 30;
    _frames = _input = _output = 0;
    _recordingClock.reset();
    _finals.clear();
    _partials.clear();
    _session = '${DateTime.now().microsecondsSinceEpoch}-$generation';
    final session = _session;
    _system = false;
    phase = AiVoicePhase.preparing;
    message = '正在准备，稍后开始说话';
    _notify();
    AiVoiceTransport? transport;
    try {
      final permission = await _capture.permission();
      if (!_current(generation)) return;
      if (!permission.granted) throw const AiVoiceException('需要麦克风权限，才能按住说话。');
      if (permission.prompted) {
        throw const AiVoiceException('麦克风已开启，请重新长按开始说话。');
      }
      final key = await loadKey().timeout(const Duration(seconds: 5));
      if (!_current(generation)) return;
      _system = key.isEmpty && systemTransport != null && systemCapture != null;
      if (key.isEmpty && !_system) {
        throw const AiVoiceException('语音识别暂不可用，请稍后重试。');
      }
      transport = _system ? systemTransport!() : transportFactory();
      _transport = transport;
      _asrSub = transport.events.listen(
        (event) {
          if (!_current(generation)) return;
          _input = math.max(_input, event.inputTokens);
          _output = math.max(_output, event.outputTokens);
          if (event.sentenceId > 0 && event.text.isNotEmpty) {
            if (event.isFinal) {
              _finals[event.sentenceId] = event.text;
              _partials.remove(event.sentenceId);
            } else if (!_finals.containsKey(event.sentenceId)) {
              _partials[event.sentenceId] = event.text;
            }
            final all = {..._finals, ..._partials};
            transcript = (all.keys.toList()..sort())
                .map((id) => all[id]!)
                .join();
            _notify();
          }
        },
        onError: (Object error) {
          if (_current(generation)) unawaited(_error(generation, error));
        },
      );
      await transport.start(key);
      if (!_current(generation) || !_held) {
        await transport.close();
        return;
      }
      _captureSub = _cap.events.listen((event) {
        if (!_current(generation) || event.session != session) return;
        if (event.type == 'level' && _acceptAudio) {
          // System recognizer: level only, no PCM; 100 ms per tick.
          _frames += 3200;
          level = event.level.clamp(0, 1);
          _notify();
        } else if (event.type == 'audio' &&
            _acceptAudio &&
            event.bytes != null) {
          _frames += event.bytes!.length;
          level = event.level.clamp(0, 1);
          try {
            transport!.add(event.bytes!);
          } catch (error) {
            unawaited(_error(generation, error));
          }
        } else if (event.type == 'limit') {
          unawaited(release());
        } else if (event.type == 'interrupted') {
          unawaited(cancel());
        } else if (event.type == 'error') {
          unawaited(
            _error(generation, const AiVoiceException('录音已中断，请重新按住说话。')),
          );
        }
      });
      _acceptAudio = true;
      _recordingClock.start();
      await _cap.start(session);
      if (!_current(generation) || !_held) {
        await _cap.cancel(session);
        return;
      }
      phase = AiVoicePhase.listening;
      message = '正在聆听';
      onReady?.call();
      _deadline = Timer(
        const Duration(seconds: 30),
        () => unawaited(release()),
      );
      _pulse = Timer.periodic(const Duration(milliseconds: 100), (_) {
        // Monotonic elapsed time avoids accumulating periodic-timer delays.
        remainingSeconds =
            ((30000 - _recordingClock.elapsedMilliseconds + 999) ~/ 1000).clamp(
              0,
              30,
            );
        _notify();
      });
      _notify();
    } catch (error) {
      if (_current(generation)) await _error(generation, error);
    }
  }

  void move(double offsetY) {
    if (!_held ||
        (phase != AiVoicePhase.listening && phase != AiVoicePhase.preparing)) {
      return;
    }
    final next = offsetY < -70;
    if (next != cancelArmed) {
      cancelArmed = next;
      _notify();
    }
  }

  Future<void> release() {
    if (!_held || _disposed) return _releasing ?? Future<void>.value();
    return _releasing = _release();
  }

  Future<void> _release() async {
    if (!_held || _disposed) return;
    _held = false;
    if (cancelArmed) {
      await cancel(feedback: true);
      return;
    }
    if (phase != AiVoicePhase.listening) {
      await cancel();
      return;
    }
    final generation = _generation;
    _deadline?.cancel();
    _pulse?.cancel();
    _recordingClock.stop();
    if (_recordingClock.elapsedMilliseconds >= 30000) remainingSeconds = 0;
    phase = AiVoicePhase.finalizing;
    message = '正在确认识别结果…';
    _notify();
    try {
      await _cap.stop(_session).timeout(const Duration(seconds: 3));
      if (!_current(generation)) return;
      _acceptAudio = false;
      if (_frames == 0) throw const AiVoiceException('没有听清，请按住后再说一次。');
      await _transport!.finish();
      if (!_current(generation)) return;
      final text = (_finals.keys.toList()..sort())
          .map((id) => _finals[id]!)
          .join()
          .trim();
      if (text.isEmpty) throw const AiVoiceException('没有识别到清晰语音，请再说一次。');
      await _cleanup();
      if (!_current(generation)) return;
      transcript = text;
      await onSubmit(
        text,
        () => _current(generation) && phase == AiVoicePhase.finalizing,
      );
      if (!_current(generation)) return;
      phase = AiVoicePhase.submitted;
      message = '已发送，助手正在处理';
      _notify();
      _hide = Timer(const Duration(milliseconds: 1800), dismiss);
    } catch (error) {
      if (_current(generation)) await _error(generation, error);
    }
  }

  Future<void> _error(int generation, Object error) async {
    if (!_current(generation)) return;
    ++_generation;
    _held = false;
    _recordingClock.stop();
    _deadline?.cancel();
    _pulse?.cancel();
    message = error is AiVoiceException
        ? error.message
        : '语音暂时不可用，请检查网络和麦克风权限后重试。';
    phase = AiVoicePhase.error;
    _acceptAudio = false;
    _notify();
    await _cleanup();
  }

  Future<void> cancel({bool feedback = false}) async {
    if (_disposed) return;
    ++_generation;
    _held = false;
    _recordingClock.stop();
    _acceptAudio = false;
    _deadline?.cancel();
    _pulse?.cancel();
    _hide?.cancel();
    phase = feedback ? AiVoicePhase.cancelled : AiVoicePhase.idle;
    message = feedback ? '已取消' : '';
    level = 0;
    _notify();
    await _cleanup();
    if (feedback && !_disposed) {
      _hide = Timer(const Duration(milliseconds: 900), dismiss);
    }
  }

  Future<void> _cleanup() async {
    final captureSub = _captureSub, asrSub = _asrSub, transport = _transport;
    final session = _session,
        input = _input,
        output = _output,
        frames = _frames;
    _captureSub = null;
    _asrSub = null;
    _transport = null;
    _input = _output = _frames = 0;
    await captureSub?.cancel();
    await asrSub?.cancel();
    try {
      await _cap.cancel(session);
    } catch (_) {}
    try {
      await transport?.close();
    } catch (_) {}
    if (onUsage != null && (input > 0 || output > 0)) {
      try {
        await onUsage!(input, output, frames * 1000 ~/ 32000);
      } catch (_) {}
    }
  }

  void dismiss() {
    if (!active && !_disposed) {
      phase = AiVoicePhase.idle;
      _notify();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _held = false;
    _recordingClock.stop();
    _acceptAudio = false;
    _deadline?.cancel();
    _pulse?.cancel();
    _hide?.cancel();
    unawaited(
      _cleanup().whenComplete(() async {
        await _capture.dispose();
        await systemCapture?.dispose();
      }),
    );
    super.dispose();
  }
}
