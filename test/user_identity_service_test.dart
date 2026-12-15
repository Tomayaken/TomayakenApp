import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';
import 'package:tomayaken_app/services/user_id_storage.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {};
  bool failDelete = false;

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }

  @override
  Future<void> delete(String userId) async {
    if (failDelete) throw Exception('Secure storage deletion failed');
    tokens.remove(userId);
  }
}

class _MemoryUserIdStorage implements UserIdStorage {
  String? userId;

  @override
  Future<String?> read() async => userId;

  @override
  Future<void> write(String userId) async {
    this.userId = userId;
  }

  @override
  Future<void> delete() async {
    userId = null;
  }
}

void main() {
  test('利用者IDを初回だけ生成して保存し、以降は同じIDを返す', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final userIdStorage = _MemoryUserIdStorage();
    final tokenStorage = _MemoryDeviceTokenStorage();
    final service = UserIdentityService(
      legacyPreferences: preferences,
      userIdStorage: userIdStorage,
      tokenStorage: tokenStorage,
    );

    final firstId = await service.getOrCreateUserId();
    final secondId = await service.getOrCreateUserId();

    expect(firstId, secondId);
    expect(userIdStorage.userId, firstId);
    expect(
      firstId,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(preferences.getString('user_id'), isNull);
  });

  test('既存IDを安全な保存先へ移行し、SharedPreferencesから削除する', () async {
    SharedPreferences.setMockInitialValues({'user_id': 'old-user-id'});
    final preferences = await SharedPreferences.getInstance();
    final userIdStorage = _MemoryUserIdStorage();
    final service = UserIdentityService(
      legacyPreferences: preferences,
      userIdStorage: userIdStorage,
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    final userId = await service.getOrCreateUserId();

    expect(userId, 'old-user-id');
    expect(userIdStorage.userId, 'old-user-id');
    expect(preferences.getString('user_id'), isNull);
  });

  test('認証失効時に現在のIDと対応するトークンを削除する', () async {
    final userIdStorage = _MemoryUserIdStorage()..userId = 'user-id';
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['user-id'] = 'expired-token';
    final service = UserIdentityService(
      userIdStorage: userIdStorage,
      tokenStorage: tokenStorage,
    );

    await service.invalidate('user-id');

    expect(userIdStorage.userId, isNull);
    expect(tokenStorage.tokens, isEmpty);
  });

  test('トークン削除に失敗した場合はIDを残して明示的に失敗する', () async {
    final userIdStorage = _MemoryUserIdStorage()..userId = 'user-id';
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['user-id'] = 'expired-token'
      ..failDelete = true;
    final service = UserIdentityService(
      userIdStorage: userIdStorage,
      tokenStorage: tokenStorage,
    );

    await expectLater(
      service.invalidate('user-id'),
      throwsA(isA<UserIdentityException>()),
    );

    expect(userIdStorage.userId, 'user-id');
    expect(tokenStorage.tokens['user-id'], 'expired-token');
  });
}
