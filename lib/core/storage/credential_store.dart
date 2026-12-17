import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredSession {
  const StoredSession({
    required this.serverUrl,
    required this.apiKey,
    required this.userId,
  });
  final String serverUrl;
  final String apiKey;
  final int userId;
}

class CredentialStore {
  const CredentialStore(this._storage);
  final FlutterSecureStorage _storage;

  static const _serverKey = 'pinepods_server';
  static const _apiKey = 'pinepods_api_key';
  static const _userKey = 'pinepods_user_id';

  /// Readable after the first unlock, so background refresh works while the
  /// phone is locked, and never restored onto another device.
  static const _ios = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  Future<StoredSession?> read() async {
    final session = _parse(await _storage.readAll(iOptions: _ios));
    if (session != null) return session;
    // Sessions saved before the accessibility change are only found with the
    // old (default) options. Move them over once; [write] replaces the old
    // items. A failed move still returns the session so the user stays in.
    final legacy = _parse(await _storage.readAll());
    if (legacy != null) {
      try {
        await write(legacy);
      } catch (_) {}
    }
    return legacy;
  }

  /// The keychain keys an item by service and account, not accessibility,
  /// and the plugin only looks for an existing item with the same
  /// accessibility. So an item saved with other options is never updated:
  /// adding beside it fails with "already in keychain". Deleting first (the
  /// plugin's delete ignores accessibility) clears whatever is there.
  Future<void> write(StoredSession session) async {
    await _put(_serverKey, session.serverUrl);
    await _put(_apiKey, session.apiKey);
    await _put(_userKey, '${session.userId}');
  }

  Future<void> _put(String key, String value) async {
    await _storage.delete(key: key, iOptions: _ios);
    await _storage.write(key: key, value: value, iOptions: _ios);
  }

  /// The plugin's deleteAll ignores accessibility, so this removes items
  /// saved with any options.
  Future<void> clear() => _storage.deleteAll(iOptions: _ios);

  static StoredSession? _parse(Map<String, String> values) {
    final server = values[_serverKey];
    final apiKey = values[_apiKey];
    final userId = int.tryParse(values[_userKey] ?? '');
    if (server == null || apiKey == null || userId == null) return null;
    return StoredSession(serverUrl: server, apiKey: apiKey, userId: userId);
  }
}
