import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;

import 'artwork_disk_cache.dart';

/// Artwork from the network, kept on disk so covers appear at once after
/// the first download, and fetched once however many sizes are drawn.
@immutable
class ArtworkImage extends ImageProvider<ArtworkImage> {
  const ArtworkImage(this.url);

  final String url;

  @visibleForTesting
  static http.Client client = http.Client();

  @visibleForTesting
  static ArtworkDiskCache cache = const ArtworkDiskCache();

  /// URLs whose bytes came from, or are already written to, the disk.
  static final Set<String> _onDisk = <String>{};

  static final Map<String, Future<Uint8List>> _inFlight =
      <String, Future<Uint8List>>{};

  /// Original bytes for [url]: disk first, else one shared download. Bytes
  /// reach the disk only once they have decoded, so an error page served as
  /// 200 never becomes a permanently broken cover.
  static Future<Uint8List> bytes(String url) =>
      _inFlight[url] ??= _fetch(url).whenComplete(() {
        // A block, not an arrow: remove() returns this very future, and
        // whenComplete would wait for it, forever.
        _inFlight.remove(url);
      });

  static Future<Uint8List> _fetch(String url) async {
    final cached = await cache.read(url);
    if (cached != null) {
      _onDisk.add(url);
      return cached;
    }
    final response = await client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw NetworkImageLoadException(
        statusCode: response.statusCode,
        uri: Uri.parse(url),
      );
    }
    return response.bodyBytes;
  }

  @override
  Future<ArtworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<ArtworkImage>(this);

  @override
  ImageStreamCompleter loadImage(
    ArtworkImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _decode(key, decode),
    scale: 1,
    debugLabel: key.url,
  );

  static Future<ui.Codec> _decode(
    ArtworkImage key,
    ImageDecoderCallback decode,
  ) async {
    final data = await bytes(key.url);
    final ui.Codec codec;
    try {
      codec = await decode(await ui.ImmutableBuffer.fromUint8List(data));
    } catch (_) {
      // Not an image after all; drop a bad disk copy so it is fetched again.
      if (_onDisk.remove(key.url)) unawaited(cache.delete(key.url));
      rethrow;
    }
    if (_onDisk.add(key.url)) unawaited(cache.write(key.url, data));
    return codec;
  }

  @override
  bool operator ==(Object other) => other is ArtworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'ArtworkImage("$url")';
}
