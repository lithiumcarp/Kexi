import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

/// Only HTTPS-origin time authorizes a shared quota rollover. No background poll.
abstract interface class AiTrustedClock {
  DateTime? get now;
  Future<DateTime> synchronize();
  Future<void> refresh();
}

class AiTimeException implements Exception {
  const AiTimeException();
  @override
  String toString() => '暂时无法校准额度时间，请检查网络后重试。此次未发送消息，也未扣除额度。';
}

/// Explicit deterministic clock for tests / host integrations.
class AiFixedClock implements AiTrustedClock {
  AiFixedClock(this.read);
  final DateTime Function() read;
  @override
  DateTime get now => read().toUtc();
  @override
  Future<DateTime> synchronize() async => now;
  @override
  Future<void> refresh() async {}
}

class AiTimeResponse {
  const AiTimeResponse(this.date, {this.age, this.status = 200});
  final String? date, age;
  final int status;
}

class AiNetworkClock implements AiTrustedClock {
  AiNetworkClock({
    Future<AiTimeResponse> Function(Uri)? fetch,
    Future<int> Function()? elapsed,
  }) : _fetch = fetch ?? _httpsDate,
       _elapsed = elapsed ?? _nativeElapsed;
  final Future<AiTimeResponse> Function(Uri) _fetch;
  final Future<int> Function() _elapsed;
  static const _channel = MethodChannel('app.ruqiclass.carp/ai-time');
  final _watch = Stopwatch();
  DateTime? _anchor;
  int? _anchorElapsed;
  DateTime? _sample;
  Future<DateTime>? _pending;

  @override
  DateTime? get now => _sample?.add(_watch.elapsed);

  static Future<int> _nativeElapsed() async =>
      (await _channel.invokeMethod<int>('elapsed'))!;

  static Future<AiTimeResponse> _httpsDate(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      return await (() async {
        final request = await client.openUrl('HEAD', uri);
        request.followRedirects = false;
        request.headers.set(
          HttpHeaders.cacheControlHeader,
          'no-cache, no-store',
        );
        final response = await request.close();
        return AiTimeResponse(
          response.headers.value(HttpHeaders.dateHeader),
          age: response.headers.value(HttpHeaders.ageHeader),
          status: response.statusCode,
        );
      })().timeout(const Duration(seconds: 4));
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<DateTime> synchronize() {
    return _pending ??= _synchronize().whenComplete(() => _pending = null);
  }

  Future<DateTime> _synchronize() async {
    for (final host in ['www.baidu.com', 'www.qq.com']) {
      try {
        final start = await _elapsed();
        final response = await _fetch(
          Uri.https(host, '/', {
            'ruqiclass_time': Random.secure().nextInt(1 << 32).toString(),
          }),
        ).timeout(const Duration(seconds: 4));
        final end = await _elapsed();
        final age = response.age == null ? 0 : int.tryParse(response.age!);
        if (response.status < 200 ||
            response.status >= 400 ||
            response.date == null ||
            age == null ||
            age < 0 ||
            age > 0 ||
            end < start ||
            end - start > 6000) {
          continue;
        }
        final date = HttpDate.parse(response.date!).toUtc();
        if (date.year < 2024 || date.year > 2100) continue;
        // Date has second precision. Anchor at receipt without adding latency,
        // so we do not grant a new period early by estimating network delay.
        _anchor = _sample = date;
        _anchorElapsed = end;
        _watch
          ..reset()
          ..start();
        return date;
      } catch (_) {
        // Independent HTTPS origin fallback; never substitute the wall clock.
      }
    }
    throw const AiTimeException();
  }

  @override
  Future<void> refresh() async {
    if (_anchor == null) return;
    try {
      final tick = await _elapsed();
      if (tick < _anchorElapsed!) throw const AiTimeException();
      _sample = _anchor!.add(Duration(milliseconds: tick - _anchorElapsed!));
      _watch
        ..reset()
        ..start();
    } catch (_) {
      _anchor = _sample = null;
      _anchorElapsed = null;
      _watch
        ..stop()
        ..reset();
    }
  }
}
