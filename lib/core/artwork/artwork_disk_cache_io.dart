import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Original artwork bytes in the app's cache folder, one file per URL. The
/// system may clear the folder when space runs low; images then download
/// again. Every failure reads as a miss, so artwork never depends on it.
class ArtworkDiskCache {
  const ArtworkDiskCache();

  static Future<Directory?>? _directory;

  static Future<Directory?> _folder() => _directory ??= () async {
    try {
      final base = await getApplicationCacheDirectory();
      return await Directory("${base.path}/artwork").create(recursive: true);
    } catch (_) {
      return null;
    }
  }();

  Future<File?> _file(String url) async {
    final folder = await _folder();
    return folder == null ? null : File('${folder.path}/${_name(url)}');
  }

  Future<Uint8List?> read(String url) async {
    try {
      final file = await _file(url);
      if (file == null || !await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(String url) async {
    try {
      final file = await _file(url);
      if (file != null && await file.exists()) await file.delete();
    } catch (_) {
      // A stale file is fetched again next time anyway.
    }
  }

  Future<void> write(String url, Uint8List bytes) async {
    try {
      final file = await _file(url);
      if (file == null) return;
      // Written aside and renamed, so a half-written file is never read.
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
    } catch (_) {
      // Caching is an optimisation only.
    }
  }

  /// FNV-1a over the URL, with its length: short, filesystem-safe names.
  static String _name(String url) {
    var hash = 0xcbf29ce484222325;
    for (final unit in url.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${hash.toUnsigned(64).toRadixString(16)}-${url.length}';
  }
}
