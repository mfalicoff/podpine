import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Reads a local audio file's loudness: one byte per 10 ms, in dBFS plus
/// 100, for `SilenceDetector`. Decoding runs natively, off the main thread,
/// once per downloaded file.
abstract interface class AudioLevelScanner {
  /// Null when the file cannot be read on this platform.
  Future<Uint8List?> scanLevels(String path);
}

class DeviceAudioLevelScanner implements AudioLevelScanner {
  const DeviceAudioLevelScanner();

  static const _channel = MethodChannel('app.podpine.podpine/audio');

  @override
  Future<Uint8List?> scanLevels(String path) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return null;
    }
    try {
      return await _channel.invokeMethod<Uint8List>('scanLevels', {
        'path': path,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
