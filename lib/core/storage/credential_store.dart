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
    // old (default) options. Move them over once.
    final legacy = _parse(await _storage.readAll());
    if (legacy != null) {
      await write(legacy);
      await _storage.deleteAll();
    }
    return legacy;
  }

  Future<void> write(StoredSession session) async {
    await _storage.write(
      key: _serverKey,
      value: session.serverUrl,
      iOptions: _ios,
    );
    await _storage.write(key: _apiKey, value: session.apiKey, iOptions: _ios);
    await _storage.write(
      key: _userKey,
      value: '${session.userId}',
      iOptions: _ios,
    );
  }

  Future<void> clear() async {
    await _storage.deleteAll(iOptions: _ios);
    await _storage.deleteAll();
  }

  static StoredSession? _parse(Map<String, String> values) {
    final server = values[_serverKey];
    final apiKey = values[_apiKey];
    final userId = int.tryParse(values[_userKey] ?? '');
    if (server == null || apiKey == null || userId == null) return null;
    return StoredSession(serverUrl: server, apiKey: apiKey, userId: userId);
  }
}
