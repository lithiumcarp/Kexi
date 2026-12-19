import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_budget.dart';
import 'ai_connection.dart';
export 'ai_connection.dart';

class AiFailure implements Exception {
  const AiFailure(
    this.message, {
    this.retryable = false,
    this.requestRejected = false,
  });
  final bool retryable;
  // Only an explicit rejection before generation may release its reservation.
  final bool requestRejected;
  final String message;
  @override
  String toString() => message;
}

class AiTool {
  AiTool(this.id, this.name, this.arguments);
  String id, name, arguments;
  Map<String, dynamic> toJson() => {
    'id': id,
    'type': 'function',
    'function': {'name': name, 'arguments': arguments},
  };
}

class AiEvent {
  const AiEvent({
    this.text = '',
    this.usage,
    this.usageReported = false,
    this.tools = const [],
    this.done = false,
    this.truncated = false,
    this.stage = '',
    this.activity = false,
    this.toolReasoning = '',
    this.publicSummary = '',
  });
  final String text;
  final String stage;
  final bool activity;
  // Ephemeral tool continuation context; never rendered or persisted in chats.
  final String toolReasoning;
  // Explicit public summary metadata only; never hidden reasoning tokens.
  final String publicSummary;
  final AiUsage? usage;
  // Distinguish an invalid usage report (null) from an ordinary data event.
  final bool usageReported;
  final List<AiTool> tools;
  final bool done;
  final bool truncated;
}

Stream<AiEvent> aiParseSse(
  Stream<List<int>> source, {
  AiPrices prices = const AiPrices(),
}) async* {
  AiUsage? usage;
  final tools = <int, AiTool>{};
  var frame = <String>[];
  var length = 0;
  var truncated = false;
  var toolReasoning = '';
  var thinkingReported = false;
  var finished = false;
  Stream<String> lines() async* {
    yield* source.transform(utf8.decoder).transform(const LineSplitter());
    // A complete final SSE data frame need not have a trailing blank line.
    // This runs only on normal EOF, never after a transport exception.
    yield '';
  }

  try {
    await for (final line in lines()) {
      if (line.isEmpty) {
        if (frame.isEmpty) continue;
        final raw = frame.join('\n');
        frame = [];
        length = 0;
        if (raw == '[DONE]') {
          yield AiEvent(
            usage: usage,
            tools: tools.values.toList(),
            done: true,
            truncated: truncated,
            toolReasoning: toolReasoning,
          );
          return;
        }
        Object? value;
        try {
          value = jsonDecode(raw);
        } catch (_) {
          throw const AiFailure('模型返回的数据格式异常，请稍后重试。');
        }
        if (value is Map &&
            value['error'] is Map &&
            (value['error'] as Map)['type'] == 'upstream_error') {
          throw const AiFailure('模型服务暂时繁忙。', retryable: true);
        }
        if (value is! Map || value['error'] != null) {
          throw const AiFailure('模型服务返回错误，请检查连接或稍后重试。');
        }
        if (value['usage'] != null) {
          // A later invalid report cannot reuse an earlier provisional value.
          usage = AiUsage.fromJson(value['usage'], prices: prices);
        }
        for (final choice in (value['choices'] as List? ?? [])) {
          if (choice is! Map) continue;
          truncated |= choice['finish_reason'] == 'length';
          finished |= const {
            'stop',
            'length',
            'tool_calls',
            'function_call',
          }.contains(choice['finish_reason']);
          final delta = choice['delta'];
          if (delta is! Map) continue;
          for (final t in (delta['tool_calls'] as List? ?? [])) {
            if (t is! Map || t['index'] is! int) continue;
            final index = t['index'] as int;
            if (index < 0 || index > 7) throw const AiFailure('课程查询数量超出限制。');
            yield const AiEvent(stage: 'tool', activity: true);
            final item = tools.putIfAbsent(index, () => AiTool('', '', ''));
            item.id += t['id'] as String? ?? '';
            final f = t['function'];
            if (f is Map) {
              item.name += f['name'] as String? ?? '';
              item.arguments += f['arguments'] as String? ?? '';
            }
            if (item.arguments.length > 16000) {
              throw const AiFailure('课程查询参数过长。');
            }
          }
          final reasoning = delta['reasoning_content'] ?? delta['reasoning'];
          if (reasoning is String && reasoning.isNotEmpty) {
            toolReasoning += reasoning;
            if (toolReasoning.length > 262144) {
              throw const AiFailure('模型思考内容过长，已停止。');
            }
            if (!thinkingReported) {
              thinkingReported = true;
              yield const AiEvent(stage: 'thinking', activity: true);
            }
          }
          // Some compatible providers expose an explicitly public summary.
          // This is optional, and is not requested via unverified parameters.
          if (delta['reasoning_summary'] case final String summary
              when summary.isNotEmpty) {
            yield AiEvent(
              stage: 'thinking',
              publicSummary: summary.substring(
                0,
                summary.length.clamp(0, 1200),
              ),
              activity: true,
            );
          }
          final text = delta['content'];
          if (text is String && text.isNotEmpty) yield AiEvent(text: text);
        }
        if (value['usage'] != null) {
          yield AiEvent(usage: usage, usageReported: true);
        }
      } else if (line.startsWith('data:')) {
        final part = line.substring(5).trimLeft();
        length += part.length;
        if (length > 262144) throw const AiFailure('模型消息过长，请新建对话。');
        frame.add(part);
      }
    }
  } on FormatException {
    throw const AiFailure('模型返回的数据格式异常，请稍后重试。');
  } on TypeError {
    throw const AiFailure('模型返回的数据字段异常，请稍后重试。');
  }
  // Compatible gateways may close after the terminal choice and usage frame
  // instead of sending the optional DONE sentinel. A partial frame is unsafe.
  if (finished && frame.isEmpty) {
    yield AiEvent(
      usage: usage,
      tools: tools.values.toList(),
      done: true,
      truncated: truncated,
      toolReasoning: toolReasoning,
    );
    return;
  }
  throw const AiFailure('连接中断，未收到完整回答。', retryable: true);
}

class AiClient {
  List<Map<String, dynamic>>? scheduleTools;
  AiConnection connection = const AiConnection.builtIn();
  HttpClient? _active;
  void cancel() {
    _active?.close(force: true);
    _active = null;
  }

  Stream<AiEvent> generate({
    required String key,
    required List<Map<String, dynamic>> messages,
    required AiEffort effort,
    required int maxOutput,
    bool tools = false,
  }) async* {
    final config = connection;
    yield const AiEvent(stage: 'connecting');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _active = client;
    var submitted = false;
    try {
      final request = await client
          .postUrl(config.url)
          .timeout(const Duration(seconds: 20));
      request.followRedirects = false;
      if (key.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      }
      request.headers.contentType = ContentType.json;
      // Mark before write: a large buffered body may start transmitting before
      // close(). Failures during/after write must not be called unsent.
      submitted = true;
      request.write(
        jsonEncode({
          'model': config.model,
          'messages': messages,
          ...config.requestFields(effort, maxOutput),
          'stream': true,
          'stream_options': {'include_usage': true},
          if (tools)
            'tools':
                scheduleTools ??
                [
                  {
                    'type': 'function',
                    'function': {
                      'name': 'query_schedule',
                      'description':
                          '只读当前课表在指定实际日期范围内的课程。查询上课时间、空闲、总结前使用。范围不超过31天。',
                      'parameters': {
                        'type': 'object',
                        'properties': {
                          'first': {
                            'type': 'string',
                            'description': 'YYYY-MM-DD',
                          },
                          'last': {
                            'type': 'string',
                            'description': 'YYYY-MM-DD',
                          },
                        },
                        'required': ['first', 'last'],
                        'additionalProperties': false,
                      },
                    },
                  },
                ],
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 45),
      );
      if (response.statusCode != 200) {
        final status = response.statusCode;
        var limited = false;
        if (status == 429) {
          try {
            final bytes = <int>[];
            await for (final chunk in response.timeout(
              const Duration(seconds: 3),
            )) {
              bytes.addAll(chunk);
              if (bytes.length > 8192) break;
            }
            final body = utf8.decode(bytes, allowMalformed: true).toLowerCase();
            limited = RegExp(
              r'insufficient|quota_exceeded|balance|credits|余额|额度不足',
            ).hasMatch(body);
          } catch (_) {}
        }
        throw AiFailure(
          switch (status) {
            401 || 403 => '连接凭证无效或已停用，请检查个人配置。',
            429 => limited ? '模型服务账户额度不足，请检查账户。' : '模型请求较多，暂时无法响应。',
            _ => '模型服务暂时无法响应。',
          },
          retryable:
              !limited &&
              (status == 429 ||
                  status == 500 ||
                  status == 502 ||
                  status == 503 ||
                  status == 504),
          requestRejected: const {
            400,
            401,
            403,
            404,
            405,
            413,
            415,
            422,
            429,
          }.contains(status),
        );
      }
      yield const AiEvent(stage: 'waiting');
      yield* aiParseSse(
        response.timeout(const Duration(seconds: 45)),
        prices: config.prices,
      );
    } on AiFailure {
      rethrow;
    } on SocketException {
      throw AiFailure(
        '网络中断或等待超时。',
        retryable: true,
        requestRejected: !submitted,
      );
    } on HttpException {
      throw AiFailure(
        '网络中断或等待超时。',
        retryable: true,
        requestRejected: !submitted,
      );
    } on TimeoutException {
      throw AiFailure(
        '网络中断或等待超时。',
        retryable: true,
        requestRejected: !submitted,
      );
    } catch (_) {
      throw const AiFailure('模型返回的数据或连接格式异常，请检查设置。');
    } finally {
      client.close(force: true);
      if (identical(_active, client)) _active = null;
    }
  }
}
