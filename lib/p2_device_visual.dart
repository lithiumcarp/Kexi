import 'dart:convert';

import 'package:flutter/services.dart';

import 'local_preferences.dart';

enum VisualPreset {
  minimal('最简'),
  light('轻量'),
  balanced('均衡'),
  refined('精致');

  const VisualPreset(this.label);
  final String label;
  LocalPreferences apply(LocalPreferences current) => current.copyWith(
    frostedGlass: this != minimal,
    liquidGlass: this == balanced || this == refined,
    gaussianQuality: this == refined
        ? GaussianQuality.high
        : GaussianQuality.standard,
    glassLevel: FrostedGlassLevel.medium,
    liquidLevel: FrostedGlassLevel.medium,
  );
}

class DeviceVisualAdvice {
  const DeviceVisualAdvice(this.name, this.profile);
  final String name;
  final VisualPreset profile;
}

String _normalize(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');

String _brandOf(String vendor, String model) {
  final v = _normalize(vendor), m = _normalize(model);
  if (v.contains('qualcomm') || v == 'qti' || v.contains('高通')) return '高通';
  if (v.contains('mediatek') || v == 'mtk' || v.contains('联发科')) return '联发科';
  if (v.contains('samsung') || v.contains('三星')) return '三星';
  if (v.contains('google') || v.contains('谷歌')) return 'Google';
  if (v.contains('unisoc') || v.contains('spreadtrum') || v.contains('紫光展锐')) {
    return '紫光展锐';
  }
  if (v.contains('hisilicon') || v.contains('huawei') || v.contains('海思')) {
    return '海思/华为';
  }
  // Vendor missing or unknown: infer from the part-number prefix.
  if (RegExp(r'^(sm|sdm|msm|qcm|qcs)\d').hasMatch(m)) return '高通';
  if (RegExp(r'^mt\d').hasMatch(m)) return '联发科';
  if (m.startsWith('s5e') || m.startsWith('exynos')) return '三星';
  if (RegExp(r'^(gs\d|zuma|tensor)').hasMatch(m)) return 'Google';
  if (RegExp(r'^(ums|t\d{3})').hasMatch(m)) return '紫光展锐';
  return '';
}

/// Qualcomm platform code names (ro.board.platform) → part numbers. Only
/// unambiguous ones; ambiguous families resolve to their cautious member.
const _qcomPlatforms = {
  'lahaina': 'sm8350',
  'kona': 'sm8250',
  'msmnile': 'sm8150',
  'kalama': 'sm8550',
  'pineapple': 'sm8650',
  'sun': 'sm8750',
  'taro': 'sm8450',
  'crow': 'sm7435',
  'parrot': 'sm7475',
  'holi': 'sm6375',
  'bengal': 'sm6225',
};

DeviceVisualAdvice? _lookup(String brand, String key, Map<String, dynamic> rules) {
  final entry = rules['$brand::$key'];
  if (entry is! Map) return null;
  final preset = VisualPreset.values
      .where((p) => p.name == entry['profile'])
      .firstOrNull;
  return preset == null
      ? null
      : DeviceVisualAdvice(entry['name'] as String, preset);
}

/// Tries model, then platform/hardware/cpuinfo. Only a trailing letter on an
/// MTK part (mt6983v) is stripped; arbitrary suffixes are never removed, so
/// an unknown variant (SM8750-X) is not guessed.
DeviceVisualAdvice? resolveDeviceVisualInfo(
  Map<String, dynamic> info,
  Map<String, dynamic> rules,
) {
  final vendor = info['manufacturer'] as String? ?? '';
  for (final raw in [info['model'], info['platform'], info['hardware'], info['cpuinfo']]) {
    if (raw is! String || raw.trim().isEmpty) continue;
    var key = _normalize(raw);
    key = _qcomPlatforms[key] ?? key;
    final brand = _brandOf(vendor, key);
    if (brand.isEmpty) continue;
    final direct = _lookup(brand, key, rules);
    if (direct != null) return direct;
    final mt = RegExp(r'^(mt\d{4})[a-z]$').firstMatch(key);
    if (mt != null) {
      final base = _lookup(brand, mt.group(1)!, rules);
      if (base != null) return base;
    }
  }
  return null;
}

DeviceVisualAdvice? resolveDeviceVisual(
  String vendor,
  String model,
  Map<String, dynamic> rules,
) {
  final normalized = _normalize(vendor);
  final brand = switch (normalized) {
    'qualcomm' || 'qti' || '高通' => '高通',
    'mediatek' || 'mtk' || '联发科' => '联发科',
    'samsung' || '三星' => '三星',
    'google' || '谷歌' => 'Google',
    'unisoc' || 'spreadtrum' || '紫光展锐' => '紫光展锐',
    'hisilicon' || 'huawei' || '海思' || '海思/华为' => '海思/华为',
    _ => '',
  };
  final entry = rules['$brand::${_normalize(model)}'];
  if (entry is! Map) return null;
  final preset = VisualPreset.values
      .where((p) => p.name == entry['profile'])
      .firstOrNull;
  return preset == null
      ? null
      : DeviceVisualAdvice(entry['name'] as String, preset);
}

class DeviceVisualResult {
  const DeviceVisualResult(
    this.rawModel,
    this.advice, {
    this.readOk = false,
    this.marketName = '',
    this.platform = '',
  });
  final String rawModel;
  final DeviceVisualAdvice? advice;

  /// The platform channel answered (vs. failed / no data at all).
  final bool readOk;
  final String marketName, platform;

  /// What the device reported, for "read but not in the rules" display.
  String get chip => rawModel.isNotEmpty ? rawModel : platform;
}

/// One read per process: the visual card and the glass gate share it.
final Future<DeviceVisualResult> deviceVisualOnce = readDeviceVisualAdvice();

Future<DeviceVisualResult> readDeviceVisualAdvice() async {
  try {
    final info = await const MethodChannel('app.ruqiclass.carp/device')
        .invokeMapMethod<String, dynamic>('soc');
    final rules = jsonDecode(
      await rootBundle.loadString('assets/device_visual.json'),
    ) as Map<String, dynamic>;
    final model = info?['model'] as String? ?? '';
    final platform =
        (info?['platform'] as String?) ??
        (info?['hardware'] as String?) ??
        '';
    return DeviceVisualResult(
      model,
      info == null ? null : resolveDeviceVisualInfo(info, rules),
      readOk: info != null,
      marketName: info?['marketName'] as String? ?? '',
      platform: platform,
    );
  } catch (_) {
    return const DeviceVisualResult('', null);
  }
}
