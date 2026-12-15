import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class DeviceTokenStorage {
  Future<String?> read(String userId);

  Future<void> write(String userId, String token);

  Future<void> delete(String userId);
}

class SecureDeviceTokenStorage implements DeviceTokenStorage {
  const SecureDeviceTokenStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  final FlutterSecureStorage _storage;

  String _key(String userId) => 'device_token_$userId';

  @override
  Future<String?> read(String userId) => _storage.read(key: _key(userId));

  @override
  Future<void> write(String userId, String token) {
    return _storage.write(key: _key(userId), value: token);
  }

  @override
  Future<void> delete(String userId) => _storage.delete(key: _key(userId));
}
