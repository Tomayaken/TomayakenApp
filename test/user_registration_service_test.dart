import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/services/api_config.dart';
import 'package:tomayaken_app/services/api_exception.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';
import 'package:tomayaken_app/services/user_session.dart';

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
    expect(request.headers.containsKey('authorization'), isFalse);
    expect(jsonDecode(request.body), {'name': '山田太郎'});
    expect(
      tokenStorage.tokens['4e2c6e7c-5f6e-4e29-9be5-0a0c2d6e8c11'],
      'device-token',
    );
  });

  test('本人属性をPUTリクエストに含める', () async {
    late http.Request request;
    final client = MockClient((receivedRequest) async {
      request = receivedRequest;
      return http.Response(jsonEncode({'deviceToken': 'device-token'}), 201);
    });

    await UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: _MemoryDeviceTokenStorage(),
    ).registerUser(
      userId: 'user-id',
      name: '山田太郎',
      attributes: {
        'gender': 'female',
        'birthYearMonth': '1985-04',
        'careNeeds': ['mobility', 'other'],
        'careNeedsOther': 'ペースメーカーを使用',
      },
    );

    expect(jsonDecode(request.body), {
      'name': '山田太郎',
      'gender': 'female',
      'birthYearMonth': '1985-04',
      'careNeeds': ['mobility', 'other'],
      'careNeedsOther': 'ペースメーカーを使用',
    });
  });

  test('配慮不要は空配列を送る', () async {
    late http.Request request;
    final client = MockClient((receivedRequest) async {
      request = receivedRequest;
      return http.Response(jsonEncode({'deviceToken': 'device-token'}), 201);
    });

    await UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: _MemoryDeviceTokenStorage(),
    ).registerUser(
      userId: 'user-id',
      name: '山田太郎',
      attributes: {'careNeeds': <String>[]},
    );

    expect(jsonDecode(request.body), {'name': '山田太郎', 'careNeeds': <String>[]});
  });

  test('世帯APIの一覧・追加・編集・削除を認証付きで呼び出す', () async {
    final requests = <http.Request>[];
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['user-id'] = 'saved-token';
    final client = MockClient((request) async {
      requests.add(request);
      final statusCode = request.method == 'POST' ? 201 : 200;
      return http.Response('{}', statusCode);
    });
    final service = UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: tokenStorage,
    );

    await service.householdRequest('user-id', 'GET');
    await service.householdRequest(
      'user-id',
      'POST',
      data: {'name': '子ども', 'careNeeds': <String>[]},
    );
    await service.householdRequest(
      'user-id',
      'PATCH',
      memberId: 'member-id',
      data: {'name': '子ども'},
    );
    await service.householdRequest('user-id', 'DELETE', memberId: 'member-id');

    expect(requests.map((request) => request.method).toList(), [
      'GET',
      'POST',
      'PATCH',
      'DELETE',
    ]);
    expect(requests.map((request) => request.url.path).toList(), [
      '/api/v1/me/household',
      '/api/v1/me/household/members',
      '/api/v1/me/household/members/member-id',
      '/api/v1/me/household/members/member-id',
    ]);
    expect(
      requests.every(
        (request) => request.headers['authorization'] == 'Bearer saved-token',
      ),
      isTrue,
    );
    expect(jsonDecode(requests[1].body), {
      'name': '子ども',
      'careNeeds': <String>[],
    });
  });

  test('滞在中メンバーの削除エラーコードを保持する', () async {
    final service = UserRegistrationService(
      client: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'error': {
                'code': 'MEMBER_CHECKED_IN',
                'message': 'Member is checked in.',
              },
            }),
          ),
          409,
        ),
      ),
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: _MemoryDeviceTokenStorage()
        ..tokens['user-id'] = 'saved-token',
    );

    await expectLater(
      service.householdRequest('user-id', 'DELETE', memberId: 'member-id'),
      throwsA(
        isA<HouseholdException>().having(
          (error) => error.code,
          'code',
          'MEMBER_CHECKED_IN',
        ),
      ),
    );
  });

  test('登録済みユーザーは保存した端末トークンで名前を更新する', () async {
    SharedPreferences.setMockInitialValues({'user_id': 'user-id'});
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['user-id'] = 'saved-token';
    final identityService = UserIdentityService(
      preferences: await SharedPreferences.getInstance(),
      tokenStorage: tokenStorage,
    );
    final session = await UserSession.load(identityService);
    final client = session.client(
      inner: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer saved-token');
        return http.Response('', 200);
      }),
    );
    addTearDown(client.close);

    await UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: tokenStorage,
    ).registerUser(userId: 'user-id', name: '山田太郎');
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
        isA<ApiException>()
            .having((error) => error.code, 'code', 'INVALID_REQUEST')
            .having(
              (error) => error.userMessage,
              'userMessage',
              '入力内容を確認してください。',
            ),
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

  test('接続先未設定時は登録リクエストを送信しない', () async {
    var requests = 0;
    final service = UserRegistrationService(
      client: MockClient((_) async {
        requests++;
        return http.Response('{}', 201);
      }),
      apiConfig: const ApiConfig(baseUrl: ''),
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    await expectLater(
      service.registerUser(userId: 'user-id', name: '名前'),
      throwsA(isA<ApiConfigurationException>()),
    );
    expect(requests, 0);
  });
}
