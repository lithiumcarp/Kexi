import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.ruqiclass.carp/ai-secrets');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const config =
      '{"endpoint":"https://example.invalid/v1","model":"example",'
      '"key":"sample-test-key","enabled":true,"inputRate":1,"outputRate":2}';
  late NativeAiSecretStore store;

  setUp(() {
    store = NativeAiSecretStore();
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('read, write and clear use the native vault contract', () async {
    String? stored;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'read':
          return stored;
        case 'write':
          stored = call.arguments as String;
          return null;
        case 'clear':
          stored = null;
          return null;
        default:
          throw MissingPluginException();
      }
    });

    expect(await store.read(), isNull);
    await store.write(config);
    expect(await store.read(), config);
    await store.clear();
    expect(await store.read(), isNull);
    expect(calls.map((call) => call.method), [
      'read',
      'write',
      'read',
      'clear',
      'read',
    ]);
    expect(calls[1].arguments, config);
    expect(calls[3].arguments, isNull);
  });

  test('read treats an absent plugin as an unconfigured store', () async {
    expect(await store.read(), isNull);
  });

  for (final method in ['read', 'write', 'clear']) {
    test('$method masks native exception messages and details', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(
          code: 'sample-test-key',
          message: config,
          details: {'key': 'sample-test-key'},
        );
      });
      final operation = switch (method) {
        'read' => store.read(),
        'write' => store.write(config),
        _ => store.clear(),
      };
      await expectLater(
        operation,
        throwsA(
          isA<AiSecretStoreException>().having(
            (error) => error.toString(),
            'safe error',
            allOf(isNot(contains('sample-test-key')), isNot(contains(config))),
          ),
        ),
      );
    });
  }

  for (final method in ['write', 'clear']) {
    test('$method fails safely when no native vault is available', () async {
      await expectLater(
        method == 'write' ? store.write(config) : store.clear(),
        throwsA(isA<AiSecretStoreException>()),
      );
    });
  }

  test(
    'invalid or oversized configurations never reach native storage',
    () async {
      var nativeCalls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        nativeCalls++;
        return null;
      });
      for (final raw in [
        '',
        'not-json',
        '[]',
        '{"key":"test"} trailing',
        jsonEncode({'key': List.filled(16384, 'a').join()}),
        jsonEncode({'key': List.filled(6000, '密').join()}),
      ]) {
        await expectLater(
          store.write(raw),
          throwsA(isA<AiSecretStoreException>()),
        );
      }
      expect(nativeCalls, 0);
    },
  );

  test('read rejects corrupt native data without clearing it', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return '{"key":';
    });
    await expectLater(store.read(), throwsA(isA<AiSecretStoreException>()));
    expect(calls, ['read']);
  });

  test('read masks an unexpected native response type', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => 42);
    await expectLater(store.read(), throwsA(isA<AiSecretStoreException>()));
  });

  test('a configuration of exactly 16 KiB is accepted', () async {
    final boundary = '{"key":"${List.filled(16374, 'a').join()}"}';
    expect(utf8.encode(boundary).length, 16384);
    String? stored;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'write') stored = call.arguments as String;
      return call.method == 'read' ? stored : null;
    });
    await store.write(boundary);
    expect(await store.read(), boundary);
  });

  test('read rejects oversized native data without deleting it', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return jsonEncode({'key': List.filled(16384, 'a').join()});
    });
    await expectLater(store.read(), throwsA(isA<AiSecretStoreException>()));
    expect(calls, ['read']);
  });
}
