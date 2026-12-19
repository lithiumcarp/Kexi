import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_voice_transport.dart';

class AsrTestServer {
  AsrTestServer(this.server);
  final HttpServer server;
  final sockets = <WebSocket>[];
  int audioBytes = 0, finished = 0;
  static Future<AsrTestServer> start() async {
    final fixture = AsrTestServer(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    fixture.server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      fixture.sockets.add(socket);
      var id = '';
      void send(String event, Map<String, dynamic> payload) => socket.add(
        jsonEncode({
          'header': {'event': event, 'task_id': id},
          'payload': payload,
        }),
      );
      socket.listen((data) {
        if (data is List<int>) {
          fixture.audioBytes += data.length;
          send('result-generated', {
            'output': {
              'sentence': {
                'sentence_id': 1,
                'text': '明天',
                'sentence_end': false,
              },
            },
          });
          return;
        }
        final body = jsonDecode(data as String) as Map;
        final header = body['header'] as Map;
        id = header['task_id'] as String;
        if (header['action'] == 'run-task') {
          send('task-started', {});
        } else if (header['action'] == 'finish-task') {
          fixture.finished++;
          send('result-generated', {
            'output': {
              'sentence': {
                'sentence_id': 1,
                'text': '明天有什么课？',
                'sentence_end': true,
              },
            },
          });
          send('task-finished', {
            'usage': {'input_tokens': 123, 'output_tokens': 9},
          });
        }
      }, onError: (Object _) {});
    });
    return fixture;
  }

  Future<WebSocket> connect(String _, Map<String, dynamic> headers) =>
      WebSocket.connect('ws://127.0.0.1:${server.port}', headers: headers);
  Future<void> close() async {
    for (final socket in sockets) {
      await socket.close();
    }
    await server.close(force: true);
  }
}

void main() {
  test('real duplex protocol emits interim and final, enforces PCM cap, and records terminal usage', () async {
    final server = await AsrTestServer.start();
    final transport = QwenVoiceTransport(connect: server.connect);
    final results = <AiAsrEvent>[];
    final sub = transport.events.listen(results.add);
    try {
      await transport.start('test-key');
      transport.add(Uint8List(960100));
      await transport.finish();
      expect(server.audioBytes, 960000);
      expect(
        results.any((result) => !result.isFinal && result.text == '明天'),
        isTrue,
      );
      expect(
        results.any((result) => result.isFinal && result.text == '明天有什么课？'),
        isTrue,
      );
      expect(results.last.inputTokens, 123);
      expect(results.last.outputTokens, 9);
      expect(server.finished, 1);
    } finally {
      await sub.cancel();
      await transport.close();
      await server.close();
    }
  });

  test(
    'cancel while handshake pending closes the late successful socket',
    () async {
      final server = await AsrTestServer.start();
      final gate = Completer<WebSocket>();
      final transport = QwenVoiceTransport(connect: (_, _) => gate.future);
      final starting = transport.start('test-key');
      await transport.close();
      final socket = await server.connect('', {});
      gate.complete(socket);
      await starting;
      await socket.done.timeout(const Duration(seconds: 2));
      expect(socket.readyState, WebSocket.closed);
      await server.close();
    },
  );
}
