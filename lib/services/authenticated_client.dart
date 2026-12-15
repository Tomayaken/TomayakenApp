import 'dart:async';

import 'package:http/http.dart' as http;

/// 利用者APIを呼ぶための HTTP クライアント。
///
/// 利用者APIのリクエストに端末トークンを `Authorization: Bearer <token>` で付ける。
/// サーバーが 401 を返したら、トークンが使えなくなったとして [onUnauthorized] を呼ぶ
/// （DB の作り直しなど。新しい利用者IDで登録し直す）。
///
/// 利用者APIを呼ぶサービス（チェックイン、世帯など）は、`http.Client` として
/// これを受け取る。公開APIには通常の HTTP クライアントを使う。
class AuthenticatedClient extends http.BaseClient {
  AuthenticatedClient({
    required Future<String?> Function() tokenProvider,
    required FutureOr<void> Function() onUnauthorized,
    http.Client? inner,
  }) : _tokenProvider = tokenProvider,
       _onUnauthorized = onUnauthorized,
       _inner = inner ?? http.Client();

  final Future<String?> Function() _tokenProvider;
  final FutureOr<void> Function() _onUnauthorized;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final token = await _tokenProvider();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    final response = await _inner.send(request);
    // トークンを付けたのに 401 なら、そのトークンはもう使えない
    if (response.statusCode == 401 && token != null) {
      await _onUnauthorized();
    }
    return response;
  }

  @override
  void close() => _inner.close();
}
