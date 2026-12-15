import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/services/authenticated_client.dart';

void main() {
  test('端末トークンを Authorization ヘッダーに付ける', () async {
    late http.Request request;
    final client = AuthenticatedClient(
      tokenProvider: () async => 'device-token',
      onUnauthorized: () => fail('401 ではないので呼ばない'),
      inner: MockClient((received) async {
        request = received;
        return http.Response('{}', 200);
      }),
    );

    await client.get(Uri.parse('https://example.com/api/v1/me/household'));

    expect(request.headers['authorization'], 'Bearer device-token');
  });

  test('端末トークンがなければヘッダーを付けない', () async {
    late http.Request request;
    final client = AuthenticatedClient(
      tokenProvider: () async => null,
      onUnauthorized: () {},
      inner: MockClient((received) async {
        request = received;
        return http.Response('{}', 200);
      }),
    );

    await client.get(Uri.parse('https://example.com/api/v1/shelters'));

    expect(request.headers.containsKey('authorization'), isFalse);
  });

  test('トークンを付けて 401 が返ったら onUnauthorized を呼ぶ', () async {
    var called = 0;
    final client = AuthenticatedClient(
      tokenProvider: () async => 'revoked-token',
      onUnauthorized: () {
        called++;
      },
      inner: MockClient((_) async => http.Response('{}', 401)),
    );

    final response = await client.get(
      Uri.parse('https://example.com/api/v1/me/household'),
    );

    expect(response.statusCode, 401);
    expect(called, 1);
  });

  test('トークンなしの 401 では onUnauthorized を呼ばない', () async {
    var called = 0;
    final client = AuthenticatedClient(
      tokenProvider: () async => null,
      onUnauthorized: () {
        called++;
      },
      inner: MockClient((_) async => http.Response('{}', 401)),
    );

    await client.get(Uri.parse('https://example.com/api/v1/me/household'));

    expect(called, 0);
  });

  test('非同期の401処理が完了してから応答を返す', () async {
    var expired = false;
    final client = AuthenticatedClient(
      tokenProvider: () async => 'revoked-token',
      onUnauthorized: () async {
        await Future<void>.delayed(Duration.zero);
        expired = true;
      },
      inner: MockClient((_) async => http.Response('{}', 401)),
    );

    await client.get(Uri.parse('https://example.com/api/v1/me/household'));

    expect(expired, isTrue);
  });
}
