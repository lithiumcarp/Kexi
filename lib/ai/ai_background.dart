import 'package:flutter/services.dart';

/// Holds only current user-initiated work; never restarts a paid request.
class AiBackgroundTask {
  static const channel = MethodChannel('app.ruqiclass.carp/ai-background');
  Future<bool> start({
    void Function()? onExpired,
    void Function()? onUnavailable,
  }) async {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'expired') onExpired?.call();
      if (call.method == 'unavailable') onUnavailable?.call();
    });
    try {
      return await channel.invokeMethod<bool>('start') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> finish() async {
    channel.setMethodCallHandler(null);
    try {
      await channel.invokeMethod<void>('finish');
    } on MissingPluginException {
      // Not available on desktop test hosts.
    } on PlatformException {
      // Native timeout also releases the task.
    }
  }
}
