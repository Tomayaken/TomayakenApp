import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';
import 'package:tomayaken_app/services/user_id_storage.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {};

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }

  @override
  Future<void> delete(String userId) async {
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
  test('ユーザー登録は指定されたUUIDと名前をPUTする', () async {
    late http.Request request;
    final tokenStorage = _MemoryDeviceTokenStorage();
    final client = MockClient((receivedRequest) async {
      request = receivedRequest;
      return http.Response(jsonEncode({'deviceToken': 'device-token'}), 201);
    });

    await UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: tokenStorage,
    ).registerUser(
      userId: '4e2c6e7c-5f6e-4e29-9be5-0a0c2d6e8c11',
      name: '山田太郎',
    );

    expect(request.method, 'PUT');
    expect(
      request.url.toString(),
      'https://example.com/api/v1/users/4e2c6e7c-5f6e-4e29-9be5-0a0c2d6e8c11',
    );
    expect(request.headers['content-type'], 'application/json');
    expect(jsonDecode(request.body), {'name': '山田太郎'});
    expect(
      tokenStorage.tokens['4e2c6e7c-5f6e-4e29-9be5-0a0c2d6e8c11'],
      'device-token',
    );
  });

  test('登録済みユーザーは保存した端末トークンで名前を更新する', () async {
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['user-id'] = 'saved-token';
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer saved-token');
      return http.Response('', 200);
    });

    await UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: tokenStorage,
    ).registerUser(userId: 'user-id', name: '山田太郎');
    expect(tokenStorage.tokens['user-id'], 'saved-token');
  });

  test('401時に利用者IDと端末トークンを破棄する', () async {
    final userIdStorage = _MemoryUserIdStorage()..userId = 'user-id';
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['user-id'] = 'expired-token';
    final identityService = UserIdentityService(
      userIdStorage: userIdStorage,
      tokenStorage: tokenStorage,
    );
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'code': 'UNAUTHORIZED', 'message': 'Unauthorized'},
        }),
        401,
      ),
    );

    await expectLater(
      UserRegistrationService(
        client: client,
        baseUri: Uri.parse('https://example.com'),
        tokenStorage: tokenStorage,
        identityService: identityService,
      ).registerUser(userId: 'user-id', name: '山田太郎'),
      throwsA(
        isA<UserRegistrationException>()
            .having((error) => error.code, 'code', 'UNAUTHORIZED')
            .having((error) => error.statusCode, 'statusCode', 401),
      ),
    );

    expect(userIdStorage.userId, isNull);
    expect(tokenStorage.tokens, isEmpty);
  });

  test('INVALID_REQUESTのエラーコードとメッセージを返す', () async {
    final client = MockClient(
      (_) async => http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'error': {
              'code': 'INVALID_REQUEST',
              'message': 'Invalid request.',
              'details': {
                'issues': [
                  {'path': 'name', 'message': '名前が不正です'},
                ],
              },
            },
          }),
        ),
        400,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );

    await expectLater(
      UserRegistrationService(
        client: client,
        baseUri: Uri.parse('https://example.com'),
        tokenStorage: _MemoryDeviceTokenStorage(),
      ).registerUser(userId: 'user-id', name: '名前'),
      throwsA(
        isA<UserRegistrationException>()
            .having((error) => error.code, 'code', 'INVALID_REQUEST')
            .having((error) => error.message, 'message', 'Invalid request.'),
      ),
    );
  });

  test('/api/v1を含むベースURLではパスを重複しない', () async {
    late http.Request request;
    final client = MockClient((receivedRequest) async {
      request = receivedRequest;
      return http.Response(jsonEncode({'deviceToken': 'device-token'}), 201);
    });

    await UserRegistrationService(
      client: client,
      baseUri: Uri.parse(
        'https://tomayaken-backend-staging.fuyu28.workers.dev/api/v1',
      ),
      tokenStorage: _MemoryDeviceTokenStorage(),
    ).registerUser(userId: 'user-id', name: '山田太郎');

    expect(
      request.url.toString(),
      'https://tomayaken-backend-staging.fuyu28.workers.dev/api/v1/users/user-id',
    );
  });
}
