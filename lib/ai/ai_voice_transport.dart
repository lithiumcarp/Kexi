import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class AiVoiceException implements Exception {
  const AiVoiceException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AiAsrEvent {
  const AiAsrEvent({
    this.sentenceId = 0,
    this.text = '',
    this.isFinal = false,
    this.inputTokens = 0,
    this.outputTokens = 0,
  });
  final int sentenceId, inputTokens, outputTokens;
  final String text;
  final bool isFinal;
}

abstract interface class AiVoiceTransport {
  Stream<AiAsrEvent> get events;
  Future<void> start(String key);
  void add(Uint8List data);
  Future<void> finish();
  Future<void> close();
}

/// Qwen duplex ASR protocol; one object owns exactly one <=30-second task.
class QwenVoiceTransport implements AiVoiceTransport {
  final Future<WebSocket> Function(String, Map<String, dynamic>) _connect;
  static final endpoint = Uri.parse(
    // R12 BYO: the user's own 百炼 key only works on the public endpoint, not
    // the former Kexi workspace host. Real-device verification pending.
    'wss://dashscope.aliyuncs.com/api-ws/v1/inference',
  );
  static const model = 'qwen-audio-3.1-asr-flash-streaming';
  final _events = StreamController<AiAsrEvent>.broadcast(sync: true);
  final _ready = Completer<void>(), _finished = Completer<void>();
  final String _id =
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}00000000000000000000000000000000'
          .substring(0, 32);
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  bool _closed = false, _started = false, _finishSent = false;
  int _audioBytes = 0;
  @override
  Stream<AiAsrEvent> get events => _events.stream;

  QwenVoiceTransport({
    Future<WebSocket> Function(String, Map<String, dynamic>)? connect,
  }) : _connect =
           connect ??
           ((url, headers) => WebSocket.connect(url, headers: headers)) {
    // Cancellation may occur before a future is awaited.
    _ready.future.ignore();
    _finished.future.ignore();
  }

  Map<String, dynamic> _command(String action) => {
    'header': {'action': action, 'task_id': _id, 'streaming': 'duplex'},
    'payload': action == 'run-task'
        ? {
            'task_group': 'audio',
            'task': 'asr',
            'function': 'recognition',
            'model': model,
            'parameters': {
              'format': 'pcm',
              'sample_rate': 16000,
              'vad_model': 'near_meeting_16k',
              'language_hints': ['zh', 'en'],
            },
            'input': <String, dynamic>{},
          }
        : {'input': <String, dynamic>{}},
  };

  @override
  Future<void> start(String key) async {
    if (_started || _closed || key.isEmpty) {
      throw const AiVoiceException('语音识别暂不可用，请稍后重试。');
    }
    _started = true;
    var timedOut = false;
    final pending = _connect(endpoint.toString(), {
      'Authorization': 'Bearer $key',
    });
    unawaited(
      pending.then<void>((socket) {
        if (timedOut) {
          unawaited(_retire(socket));
        }
      }, onError: (Object _) {}),
    );
    final socket = await pending.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        timedOut = true;
        throw const AiVoiceException('语音连接超时，请检查网络后重试。');
      },
    );
    if (_closed) {
      await _retire(socket);
      return;
    }
    _socket = socket;
    socket.pingInterval = const Duration(seconds: 10);
    _subscription = socket.listen(
      _receive,
      onError: (Object _) => _fail(),
      onDone: () {
        if (!_closed && !_finished.isCompleted) _fail();
      },
    );
    socket.add(jsonEncode(_command('run-task')));
    await _ready.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => throw const AiVoiceException('语音识别启动超时，请重试。'),
    );
  }

  // A late connection has no listener yet. Listen while closing so the close
  // handshake is consumed instead of leaving an open inbound socket behind.
  static Future<void> _retire(WebSocket socket) async {
    final done = Completer<void>();
    final sub = socket.listen(
      (_) {},
      onError: (Object _) {
        if (!done.isCompleted) done.complete();
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
    );
    try {
      await socket.close(WebSocketStatus.normalClosure);
      await done.future.timeout(const Duration(seconds: 2));
    } catch (_) {
      /* Bounded cleanup on broken networks. */
    } finally {
      await sub.cancel();
    }
  }

  void _fail([String message = '语音连接已中断，请重新按住说话。']) {
    final error = AiVoiceException(message);
    if (!_ready.isCompleted) _ready.completeError(error);
    if (!_finished.isCompleted) _finished.completeError(error);
    if (!_events.isClosed && !_closed) _events.addError(error);
  }

  void _receive(dynamic data) {
    if (_closed) return;
    try {
      if (data is! String || data.length > 128 * 1024) {
        _fail();
        return;
      }
      final body = jsonDecode(data) as Map<String, dynamic>;
      final header = body['header'] as Map<String, dynamic>;
      if (header['task_id'] != _id) return;
      switch (header['event']) {
        case 'task-started':
          if (!_ready.isCompleted) _ready.complete();
        case 'task-failed':
          _fail('语音识别暂时不可用，请稍后重试。');
        case 'task-finished':
          if (!_finishSent) {
            _fail();
            return;
          }
          final payload = body['payload'] as Map<String, dynamic>? ?? const {};
          final usage = payload['usage'] as Map<String, dynamic>? ?? const {};
          if (usage.isNotEmpty) {
            _events.add(
              AiAsrEvent(
                inputTokens: (usage['input_tokens'] as num?)?.toInt() ?? 0,
                outputTokens: (usage['output_tokens'] as num?)?.toInt() ?? 0,
              ),
            );
          }
          if (!_finished.isCompleted) _finished.complete();
        case 'result-generated':
          final payload = body['payload'] as Map<String, dynamic>;
          final output = payload['output'] as Map<String, dynamic>? ?? const {};
          final sentence =
              output['sentence'] as Map<String, dynamic>? ?? const {};
          if (sentence['heartbeat'] == true) return;
          final usage =
              payload['usage'] as Map<String, dynamic>? ??
              output['usage'] as Map<String, dynamic>? ??
              const {};
          final text = sentence['text'] as String? ?? '';
          if (text.length > 16000) {
            _fail();
            return;
          }
          _events.add(
            AiAsrEvent(
              sentenceId: (sentence['sentence_id'] as num?)?.toInt() ?? 0,
              text: text,
              isFinal: sentence['sentence_end'] == true,
              inputTokens: (usage['input_tokens'] as num?)?.toInt() ?? 0,
              outputTokens: (usage['output_tokens'] as num?)?.toInt() ?? 0,
            ),
          );
      }
    } catch (_) {
      _fail();
    }
  }

  @override
  void add(Uint8List data) {
    if (_closed || !_ready.isCompleted || _finishSent) return;
    // 16000Hz * 2 bytes * 30s, including frames received while stopping.
    final left = 960000 - _audioBytes;
    if (left <= 0) return;
    final count = data.length < left ? data.length : left;
    try {
      _socket?.add(
        count == data.length ? data : Uint8List.sublistView(data, 0, count),
      );
      _audioBytes += count;
    } catch (_) {
      _fail();
    }
  }

  @override
  Future<void> finish() async {
    if (_closed || _socket == null) {
      throw const AiVoiceException('语音连接已结束，请重试。');
    }
    if (!_finishSent) {
      _finishSent = true;
      _socket!.add(jsonEncode(_command('finish-task')));
    }
    await _finished.future.timeout(
      const Duration(seconds: 7),
      onTimeout: () => throw const AiVoiceException('未收到完整识别结果，请重新说一次。'),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (!_ready.isCompleted) {
      _ready.completeError(const AiVoiceException('已取消'));
    }
    if (!_finished.isCompleted) {
      _finished.completeError(const AiVoiceException('已取消'));
    }
    try {
      await _socket?.close(WebSocketStatus.normalClosure);
    } catch (_) {}
    await _subscription?.cancel();
    await _events.close();
  }
}
