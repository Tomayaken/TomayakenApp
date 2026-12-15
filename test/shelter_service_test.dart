import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/services/api_config.dart';
import 'package:tomayaken_app/services/api_exception.dart';
import 'package:tomayaken_app/services/shelter_service.dart';

void main() {
  test('避難所一覧を取得してモデルへ変換する', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/shelters');
      expect(request.headers.containsKey('authorization'), isFalse);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'shelters': [
              {
                'id': 'shelter-1',
                'name': '中央避難所',
                'latitude': 35.68,
                'longitude': 139.76,
                'crowding': '空き',
                'distanceMeters': 850,
              },
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final shelters = await ShelterService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
    ).fetchShelters();

    expect(shelters, hasLength(1));
    expect(shelters.single.name, '中央避難所');
    expect(shelters.single.distanceMeters, 850);
  });

  test('バックエンドのitems形式の避難所一覧を取得する', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/shelters');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'items': [
              {
                'id': '01a19fe0-339a-77ad-8adf-2fd52c8110fa',
                'name': '第一小学校',
                'latitude': 35.6812,
                'longitude': 139.7671,
              },
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final shelters = await ShelterService(
      client: client,
      baseUri: Uri.parse(
        'https://tomayaken-backend-staging.fuyu28.workers.dev/api/v1',
      ),
    ).fetchShelters();

    expect(shelters, hasLength(1));
    expect(shelters.single.name, '第一小学校');
  });

  test('避難所詳細を取得する', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/shelters/shelter-1');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'id': 'shelter-1',
            'name': '中央避難所',
            'latitude': 35.68,
            'longitude': 139.76,
            'address': '東京都千代田区',
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final shelter = await ShelterService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
    ).fetchShelter('shelter-1');

    expect(shelter.address, '東京都千代田区');
  });

  test('接続先未設定時は通信しない', () async {
    var requests = 0;
    final service = ShelterService(
      client: MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
      apiConfig: const ApiConfig(baseUrl: ''),
    );

    await expectLater(
      service.fetchShelters(),
      throwsA(isA<ApiConfigurationException>()),
    );
    expect(requests, 0);
  });

  test('エラーコードから共通の利用者向け文言を返す', () async {
    final service = ShelterService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'SHELTER_NOT_FOUND',
              'message': 'Do not show this',
            },
          }),
          404,
        ),
      ),
      baseUri: Uri.parse('https://example.com'),
    );

    await expectLater(
      service.fetchShelter('missing'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.code, 'code', 'SHELTER_NOT_FOUND')
            .having(
              (error) => error.userMessage,
              'userMessage',
              '避難所情報が見つかりません。',
            ),
      ),
    );
  });
}
