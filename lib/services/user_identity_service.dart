import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'device_token_storage.dart';
import 'user_id_storage.dart';

class UserIdentityService {
  UserIdentityService({
    SharedPreferences? legacyPreferences,
    UserIdStorage userIdStorage = const SecureUserIdStorage(),
    DeviceTokenStorage tokenStorage = const SecureDeviceTokenStorage(),
    Uuid uuid = const Uuid(),
  }) : _legacyPreferences = legacyPreferences,
       _userIdStorage = userIdStorage,
       _tokenStorage = tokenStorage,
       _uuid = uuid;

  static const _userIdKey = 'user_id';

  final SharedPreferences? _legacyPreferences;
  final UserIdStorage _userIdStorage;
  final DeviceTokenStorage _tokenStorage;
  final Uuid _uuid;

  Future<String> getOrCreateUserId() async {
    final storedUserId = await _userIdStorage.read();
    if (storedUserId != null && storedUserId.isNotEmpty) {
      await _removeLegacyUserId();
      return storedUserId;
    }

    final legacyUserId = _legacyPreferences?.getString(_userIdKey);
    if (legacyUserId != null && legacyUserId.isNotEmpty) {
      await _userIdStorage.write(legacyUserId);
      await _removeLegacyUserId();
      return legacyUserId;
    }

    final userId = _uuid.v4();
    await _userIdStorage.write(userId);
    return userId;
  }

  Future<void> invalidate(String userId) async {
    try {
      await _tokenStorage.delete(userId);
      final storedUserId = await _userIdStorage.read();
      if (storedUserId == userId) {
        await _userIdStorage.delete();
      }
    } on Exception catch (error) {
      throw UserIdentityException('認証情報を安全に削除できませんでした。', error);
    }
  }

  Future<void> _removeLegacyUserId() async {
    final preferences = _legacyPreferences;
    if (preferences == null || preferences.getString(_userIdKey) == null) {
      return;
    }
    final removed = await preferences.remove(_userIdKey);
    if (!removed) {
      throw const UserIdentityException('利用者IDを安全に移行できませんでした。');
    }
  }
}

class UserIdentityException implements Exception {
  const UserIdentityException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null ? message : '$message: $cause';
}
