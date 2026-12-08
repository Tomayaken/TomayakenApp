import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'device_token_storage.dart';

class UserIdentityService {
  UserIdentityService({
    required SharedPreferences preferences,
    DeviceTokenStorage tokenStorage = const SecureDeviceTokenStorage(),
    Uuid uuid = const Uuid(),
  }) : _preferences = preferences,
       _tokenStorage = tokenStorage,
       _uuid = uuid;

  static const _userIdKey = 'user_id';

  final SharedPreferences _preferences;
  final DeviceTokenStorage _tokenStorage;
  final Uuid _uuid;

  Future<String> getOrCreateUserId() async {
    final storedUserId = _preferences.getString(_userIdKey);
    if (storedUserId != null && storedUserId.isNotEmpty) {
      if (await _tokenStorage.read(storedUserId) != null) {
        return storedUserId;
      }
    }

    final userId = _uuid.v4();
    final saved = await _preferences.setString(_userIdKey, userId);
    if (!saved) {
      throw const UserIdentityException('利用者IDを保存できませんでした。');
    }
    return userId;
  }
}

class UserIdentityException implements Exception {
  const UserIdentityException(this.message);

  final String message;

  @override
  String toString() => message;
}
