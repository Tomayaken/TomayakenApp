import 'package:flutter_test/flutter_test.dart';
import 'package:tomayaken_app/services/api_config.dart';

void main() {
  test('origin URLにAPI prefixを追加する', () {
    final config = ApiConfig(baseUrl: 'https://api.example.test');

    expect(
      config.endpoint('/disasters/active').toString(),
      'https://api.example.test/api/v1/disasters/active',
    );
  });

  test('API prefix付きURLと既存のパスを保持し、prefixを重複させない', () {
    final config = ApiConfig(baseUrl: 'https://api.example.test/proxy/api/v1/');

    expect(
      config.endpoint('/api/v1/shelters/nearby').toString(),
      'https://api.example.test/proxy/api/v1/shelters/nearby',
    );
  });

  test('クエリパラメーターをendpointに追加する', () {
    final config = ApiConfig(baseUrl: 'http://192.168.1.20:3000');

    expect(
      config
          .endpoint(
            '/shelters/nearby',
            queryParameters: {'latitude': '35.0', 'longitude': '139.0'},
          )
          .queryParameters,
      {'latitude': '35.0', 'longitude': '139.0'},
    );
  });

  test('接続先未設定や不正なURLを拒否する', () {
    for (final baseUrl in ['', 'not a URL', 'file:///tmp/api']) {
      expect(
        () => ApiConfig(baseUrl: baseUrl).endpoint('/disasters/active'),
        throwsA(isA<ApiConfigurationException>()),
      );
    }
  });
}
