import 'dart:math';

import 'package:flutter/services.dart';

String storageSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var index = 0;
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[index]}';
}

int _bytes(Map<Object?, Object?> map, String field, {int? fallback}) {
  if (!map.containsKey(field) && fallback != null) return fallback;
  final value = map[field];
  if (value is! int || value < 0) {
    throw const FormatException('存储统计数据无效');
  }
  return value;
}

class StorageUsage {
  StorageUsage.fromMap(Map<Object?, Object?> map)
    : appBytes = _bytes(map, 'appBytes'),
      dataBytes = _bytes(map, 'dataBytes'),
      systemCacheBytes = _bytes(map, 'cacheBytes'),
      courseBytes = _bytes(map, 'courseBytes'),
      preferencesBytes = _bytes(map, 'preferencesBytes'),
      avatarBytes = _bytes(map, 'avatarBytes'),
      aiBytes = _bytes(map, 'aiBytes', fallback: 0),
      aiDatabaseBytes = _bytes(map, 'aiDatabaseBytes', fallback: 0),
      aiSupportBytes = _bytes(map, 'aiSupportBytes', fallback: 0),
      hasAiMeasurement = map.containsKey('aiBytes'),
      hasAiDetails =
          map.containsKey('aiDatabaseBytes') &&
          map.containsKey('aiSupportBytes'),
      measuredCacheBytes = _bytes(map, 'measuredCacheBytes'),
      measuredDataBytes = map.containsKey('measuredDataBytes')
          ? _bytes(map, 'measuredDataBytes')
          : null,
      clearableCacheBytes = map.containsKey('clearableCacheBytes')
          ? _bytes(map, 'clearableCacheBytes')
          : null,
      estimated = map['estimated'] is bool
          ? map['estimated'] as bool
          : throw const FormatException('存储统计数据无效') {
    if (clearableCacheBytes != null &&
        clearableCacheBytes! > measuredCacheBytes) {
      throw const FormatException('存储统计数据无效');
    }
  }
  final int appBytes,
      dataBytes,
      systemCacheBytes,
      courseBytes,
      preferencesBytes,
      avatarBytes,
      aiBytes,
      aiDatabaseBytes,
      aiSupportBytes,
      measuredCacheBytes;
  final int? measuredDataBytes, clearableCacheBytes;
  final bool estimated, hasAiMeasurement, hasAiDetails;
  bool get hasFileMeasurement => measuredDataBytes != null;
  int get cacheBytes => measuredCacheBytes;
  int? get retainedCacheBytes => clearableCacheBytes == null
      ? null
      : max(0, measuredCacheBytes - clearableCacheBytes!);
  // Android dataBytes includes cache; allocated and file totals are separate.
  int get totalBytes => appBytes + dataBytes;
  int get classifiedBytes =>
      courseBytes + preferencesBytes + avatarBytes + aiBytes;
  int get userBytes => measuredDataBytes ?? classifiedBytes;
  int? get otherBytes => measuredDataBytes == null
      ? null
      : max(0, measuredDataBytes! - classifiedBytes);
}

class CacheClearResult {
  CacheClearResult.fromMap(Map<Object?, Object?> map)
    : removedBytes = _bytes(map, 'removedBytes'),
      failures = _bytes(map, 'failures'),
      retainedBytes = _bytes(map, 'retainedBytes', fallback: 0);
  final int removedBytes, failures, retainedBytes;
}

class LocalStorage {
  static const channel = MethodChannel('app.ruqiclass.carp/storage');
  Future<StorageUsage> read() async => StorageUsage.fromMap(
    (await channel.invokeMapMethod<Object?, Object?>('read'))!,
  );
  Future<CacheClearResult> clearCache() async => CacheClearResult.fromMap(
    (await channel.invokeMapMethod<Object?, Object?>('clearCache'))!,
  );
}
