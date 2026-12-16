import 'dart:typed_data';

/// Web keeps artwork in the browser's HTTP cache; nothing is stored here.
class ArtworkDiskCache {
  const ArtworkDiskCache();

  Future<Uint8List?> read(String url) async => null;

  Future<void> delete(String url) async {}

  Future<void> write(String url, Uint8List bytes) async {}
}
