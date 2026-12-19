import 'dart:convert';

import 'package:flutter/services.dart';

/// Stores the complete configuration as one encrypted native record.
abstract interface class AiSecretStore {
  Future<String?> read();
  Future<void> write(String config);
  Future<void> clear();
}

class AiSecretStoreException implements Exception {
  const AiSecretStoreException();

  @override
  String toString() => '无法读取或保存助手配置，请稍后重试。';
}

class NativeAiSecretStore implements AiSecretStore {
  NativeAiSecretStore({MethodChannel? channel})
    : _channel =
          channel ?? const MethodChannel('app.ruqiclass.carp/ai-secrets');

  final MethodChannel _channel;
  static const _maxConfigBytes = 16 * 1024;

  void _validate(String config) {
    if (config.length > _maxConfigBytes ||
        utf8.encode(config).length > _maxConfigBytes ||
        jsonDecode(config) is! Map<String, dynamic>) {
      throw const AiSecretStoreException();
    }
  }

  @override
  Future<String?> read() async {
    try {
      final config = await _channel.invokeMethod<String>('read');
      if (config != null) _validate(config);
      return config;
    } on MissingPluginException {
      // Flutter tests and unsupported hosts have no Android vault.
      return null;
    } catch (_) {
      throw const AiSecretStoreException();
    }
  }

  @override
  Future<void> write(String config) async {
    try {
      _validate(config);
      await _channel.invokeMethod<void>('write', config);
    } catch (_) {
      throw const AiSecretStoreException();
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clear');
    } catch (_) {
      throw const AiSecretStoreException();
    }
  }
}

/// Shared bootstrap is independent of the per-install personal Keystore record.
class NativeAiBuiltInSecrets {
  static const _channel = MethodChannel('app.ruqiclass.carp/ai-secrets');
  Future<Map<String, String>> read() async {
    try {
      final result = await _channel.invokeMapMethod<String, String>('builtIns');
      return result ?? const {};
    } on MissingPluginException {
      return const {}; // Unit tests / unsupported desktop hosts only.
    } catch (_) {
      throw const AiSecretStoreException();
    }
  }
}
