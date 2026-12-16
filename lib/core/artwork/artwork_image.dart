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

  static final Map<String, Future<Uint8List>> _inFlight =
      <String, Future<Uint8List>>{};

  /// Original bytes for [url]: disk first, else one shared download.
  static Future<Uint8List> bytes(String url) =>
      _inFlight[url] ??= _fetch(url).whenComplete(() {
        // A block, not an arrow: remove() returns this very future, and
        // whenComplete would wait for it, forever.
        _inFlight.remove(url);
      });

  static Future<Uint8List> _fetch(String url) async {
    final cached = await cache.read(url);
    if (cached != null) return cached;
    final response = await client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw NetworkImageLoadException(
        statusCode: response.statusCode,
        uri: Uri.parse(url),
      );
    }
    unawaited(cache.write(url, response.bodyBytes));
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
    return decode(await ui.ImmutableBuffer.fromUint8List(data));
  }

  @override
  bool operator ==(Object other) => other is ArtworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'ArtworkImage("$url")';
}
