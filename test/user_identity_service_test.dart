import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {};

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }
}

void main() {
  test('利用者IDを初回だけ生成して保存し、以降は同じIDを返す', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final tokenStorage = _MemoryDeviceTokenStorage();
    final service = UserIdentityService(
      preferences: preferences,
      tokenStorage: tokenStorage,
    );

    final firstId = await service.getOrCreateUserId();
    await tokenStorage.write(firstId, 'device-token');
    final secondId = await service.getOrCreateUserId();

    expect(firstId, secondId);
    expect(
      firstId,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(preferences.getString('user_id'), firstId);
  });

  test('currentToken は保存したIDの端末トークンを返す', () async {
    SharedPreferences.setMockInitialValues({'user_id': 'saved-user'});
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['saved-user'] = 'saved-token';
    final service = UserIdentityService(
      preferences: await SharedPreferences.getInstance(),
      tokenStorage: tokenStorage,
    );

    expect(await service.currentToken(), 'saved-token');
  });

  test('resetUserId は新しいIDを保存し、前のIDのトークンは使わなくなる', () async {
    SharedPreferences.setMockInitialValues({'user_id': 'saved-user'});
    final preferences = await SharedPreferences.getInstance();
    final service = UserIdentityService(
      preferences: preferences,
      tokenStorage: _MemoryDeviceTokenStorage()
        ..tokens['saved-user'] = 'saved-token',
    );

    final newId = await service.resetUserId();

    expect(newId, isNot('saved-user'));
    expect(preferences.getString('user_id'), newId);
    expect(await service.currentToken(), isNull);
  });

  test('登録トークンを失った保存済みIDは新しいIDへ切り替える', () async {
    SharedPreferences.setMockInitialValues({'user_id': 'old-user-id'});
    final preferences = await SharedPreferences.getInstance();
    final service = UserIdentityService(
      preferences: preferences,
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    final userId = await service.getOrCreateUserId();

    expect(userId, isNot('old-user-id'));
    expect(preferences.getString('user_id'), userId);
  });
}
