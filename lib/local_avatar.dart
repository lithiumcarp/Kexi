import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

/// Avatar photos (`avatar-*.jpg`, ≤1 MB) and, since R12, the app wallpaper
/// (`wallpaper-*.jpg`, ≤3 MB) share one private directory and picker.
class LocalAvatarStorage {
  LocalAvatarStorage({Future<String> Function()? directory})
    : _directory = directory ?? _nativeDirectory;
  static const channel = MethodChannel('app.ruqiclass.carp/avatar');
  final Future<String> Function() _directory;
  Future<String>? _root;
  String? _readyRoot;
  static final _validName = RegExp(r'^(avatar|wallpaper)-[a-zA-Z0-9-]+\.jpg$');

  /// Longest edge requested for wallpaper picks (avatar keeps native 1024).
  static const wallpaperMaxEdge = 2160;
  static const _avatarLimit = 1024 * 1024, _wallpaperLimit = 3 * 1024 * 1024;
  File? cachedFile(String name) {
    if (!_validName.hasMatch(name)) {
      throw ArgumentError('无效头像文件名');
    }
    return _readyRoot == null ? null : File(path.join(_readyRoot!, name));
  }

  static Future<String> _nativeDirectory() async =>
      (await channel.invokeMethod<String>('directory'))!;
  Future<Uint8List?> pick({int? maxEdge}) => channel.invokeMethod<Uint8List>(
    'pick',
    maxEdge == null ? null : {'maxEdge': maxEdge},
  );
  Future<Uint8List> crop(Uint8List bytes, Rect rect) async {
    final result = await channel.invokeMethod<Uint8List>('crop', {
      'bytes': bytes,
      'left': rect.left,
      'top': rect.top,
      'size': rect.width,
    });
    if (result == null || result.isEmpty || result.length > 1024 * 1024) {
      throw StateError('头像裁切失败，请重试');
    }
    return result;
  }

  Future<File> file(String name) async {
    if (!_validName.hasMatch(name)) {
      throw ArgumentError('无效头像文件名');
    }
    try {
      final root = await (_root ??= _directory());
      _readyRoot = root;
      return File(path.join(root, name));
    } catch (_) {
      _root = null;
      rethrow;
    }
  }

  Future<String> write(Uint8List bytes, {bool wallpaper = false}) async {
    if (bytes.isEmpty ||
        bytes.length > (wallpaper ? _wallpaperLimit : _avatarLimit)) {
      throw ArgumentError(wallpaper ? '壁纸图片无效或过大' : '头像图片无效或过大');
    }
    final name =
        '${wallpaper ? 'wallpaper' : 'avatar'}-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}.jpg';
    final target = await file(name);
    try {
      await target.parent.create(recursive: true);
      await target.writeAsBytes(bytes, flush: true);
      return name;
    } catch (_) {
      await remove(name);
      rethrow;
    }
  }

  Future<void> remove(String? name) async {
    if (name == null) return;
    try {
      final target = await file(name);
      if (await target.exists()) await target.delete();
    } catch (_) {
      // Cleanup failure must not turn a committed profile save into a failure.
    }
  }
}
