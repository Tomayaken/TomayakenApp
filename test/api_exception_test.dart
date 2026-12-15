import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tomayaken_app/services/api_exception.dart';

void main() {
  test('codeから利用者向け文言を選び、サーバーmessageを表示しない', () {
    final error = ApiException.fromResponse(
      http.Response(
        jsonEncode({
          'error': {
            'code': 'INVALID_REQUEST',
            'message': 'Developer-only server message.',
            'details': {'field': 'name'},
          },
        }),
        400,
      ),
    );

    expect(error.code, 'INVALID_REQUEST');
    expect(error.details, {'field': 'name'});
    expect(error.userMessage, '入力内容を確認してください。');
    expect(error.toString(), isNot(contains('Developer-only')));
  });

  test('未知コードや不正なJSONは共通の安全な文言になる', () {
    final unknown = ApiException.fromResponse(
      http.Response(
        jsonEncode({
          'error': {'code': 'UNKNOWN_CODE', 'message': 'Private details'},
        }),
        400,
      ),
    );
    final malformed = ApiException.fromResponse(http.Response('not json', 503));

    expect(unknown.userMessage, contains('時間をおいて'));
    expect(malformed.code, isNull);
    expect(malformed.userMessage, contains('時間をおいて'));
  });

  test('エラーコードがない401はUNAUTHORIZEDとして扱う', () {
    final error = ApiException.fromResponse(http.Response('{}', 401));

    expect(error.code, 'UNAUTHORIZED');
    expect(error.userMessage, '認証情報が無効になりました。もう一度登録してください。');
  });
}
