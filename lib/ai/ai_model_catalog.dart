import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_connection.dart';

/// Thrown with a user-facing Chinese message.
class AiCatalogFailure implements Exception {
  const AiCatalogFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

String aiHttpErrorText(int status) => switch (status) {
  400 => '请求被拒绝（400）：模型名或参数可能不被该服务支持。',
  401 => '密钥无效（401），请检查是否复制完整。',
  402 => '账户余额不足（402）。',
  403 => '没有权限（403）：密钥未开通该模型或地区受限。',
  404 => '地址不对（404）：请核对接口地址或模型名。',
  429 => '请求过多或额度用尽（429），稍后再试。',
  >= 500 => '服务暂时出错（$status），稍后再试。',
  _ => '服务返回 $status。',
};

String aiNetworkErrorText(Object e) => switch (e) {
  TimeoutException() => '连接超时：检查网络，或该地址在当前网络无法访问。',
  HandshakeException() => '安全连接失败：证书异常或地址不是 HTTPS 服务。',
  SocketException() => '连不上服务器：检查地址、网络，局域网服务需与手机在同一 Wi-Fi。',
  _ => '网络请求失败。',
};

void _auth(HttpClientRequest r, AiConnection c, String key) {
  if (key.isEmpty) return;
  r.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
  if (c.provider == 'anthropic') {
    r.headers.set('x-api-key', key);
    r.headers.set('anthropic-version', '2023-06-01');
  }
}

/// Fetches the provider's model list. Throws [AiCatalogFailure].
Future<List<AiRemoteModel>> aiFetchModels(
  AiConnection connection,
  String key, {
  HttpClient Function()? client,
}) async {
  final http = (client ?? HttpClient.new)()
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await http
        .getUrl(connection.modelsUrl)
        .timeout(const Duration(seconds: 12));
    req.followRedirects = false;
    _auth(req, connection, key);
    final res = await req.close().timeout(const Duration(seconds: 20));
    final body = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw AiCatalogFailure(aiHttpErrorText(res.statusCode));
    }
    try {
      return aiParseModelList(body);
    } catch (_) {
      throw const AiCatalogFailure('模型列表格式无法识别，可手动填写模型名。');
    }
  } on AiCatalogFailure {
    rethrow;
  } catch (e) {
    throw AiCatalogFailure(aiNetworkErrorText(e));
  } finally {
    http.close(force: true);
  }
}

/// Sends a 1-token chat request; returns null when it works.
Future<String?> aiTestConnection(
  AiConnection connection,
  String key, {
  HttpClient Function()? client,
}) async {
  final http = (client ?? HttpClient.new)()
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await http
        .postUrl(connection.url)
        .timeout(const Duration(seconds: 12));
    req.followRedirects = false;
    _auth(req, connection, key);
    req.headers.contentType = ContentType.json;
    final fields = connection.requestFields(AiEffort.low, 16);
    req.write(
      jsonEncode({
        'model': connection.model,
        'messages': [
          {'role': 'user', 'content': 'ping'},
        ],
        ...fields,
        'stream': false,
      }),
    );
    final res = await req.close().timeout(const Duration(seconds: 40));
    await res.drain<void>().timeout(const Duration(seconds: 20));
    return res.statusCode == 200 ? null : aiHttpErrorText(res.statusCode);
  } catch (e) {
    return aiNetworkErrorText(e);
  } finally {
    http.close(force: true);
  }
}
