import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class UserIdStorage {
  Future<String?> read();

  Future<void> write(String userId);

  Future<void> delete();
}

class SecureUserIdStorage implements UserIdStorage {
  const SecureUserIdStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const _key = 'user_id';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String userId) => _storage.write(key: _key, value: userId);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}
