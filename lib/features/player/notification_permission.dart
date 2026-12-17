import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Asks for Android 13's notification permission, which the playback
/// notification needs on some phones. That notification is also what puts
/// the player in the notification shade and on the lock screen. Stock
/// Android exempts media notifications from the permission, but some
/// manufacturers' systems (ColorOS on OPPO phones, for one) do not, and
/// without it the controls never appear.
class NotificationPermission {
  NotificationPermission._();

  static const _channel = MethodChannel('app.podpine.podpine/notifications');
  static bool _asked = false;

  /// Asks once per run, and only on Android. Android itself stops showing
  /// the prompt after it has been refused twice.
  static Future<void> requestOnce() async {
    if (_asked || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _asked = true;
    try {
      await _channel.invokeMethod<bool>('request');
    } on PlatformException {
      // Playback works without it; only the system controls are missing.
    } on MissingPluginException {
      // Tests and platforms without the channel.
    }
  }
}
