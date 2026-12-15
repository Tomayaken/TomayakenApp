import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException({required this.statusCode, this.code, this.details});

  factory ApiException.fromResponse(http.Response response) {
    String? code;
    Object? details;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final responseCode = error['code'];
          if (responseCode is String) code = responseCode;
          details = error['details'];
        }
      }
    } on FormatException {
      // Non-JSON error bodies are represented by statusCode and a generic message.
    }

    code ??= switch (response.statusCode) {
      401 => 'UNAUTHORIZED',
      403 => 'FORBIDDEN',
      _ => null,
    };
    return ApiException(
      statusCode: response.statusCode,
      code: code,
      details: details,
    );
  }

  final int statusCode;
  final String? code;
  final Object? details;

  String get userMessage => switch (code) {
    'INVALID_REQUEST' => '入力内容を確認してください。',
    'UNAUTHORIZED' => '認証情報が無効になりました。もう一度登録してください。',
    'FORBIDDEN' => 'この操作を行う権限がありません。',
    'USER_NOT_FOUND' => '利用者情報が見つかりません。',
    'SHELTER_NOT_FOUND' => '避難所情報が見つかりません。',
    'DISASTER_NOT_FOUND' => '災害情報が見つかりません。',
    'NO_ACTIVE_DISASTER' => '現在、対応中の災害はありません。',
    'ALREADY_CHECKED_IN' => '別の避難所にチェックイン済みです。移動する場合は、先にチェックアウトしてください。',
    'CHECKIN_NOT_FOUND' => 'チェックイン情報が見つかりません。',
    'NOT_CHECKED_IN' => 'チェックインされていません。',
    'MEMBER_CHECKED_IN' => '滞在中の世帯メンバーがいるため、先にチェックアウトしてください。',
    'INVALID_RESPONSE' => 'サーバーから正しい応答を受け取れませんでした。時間をおいて再度お試しください。',
    _ => '処理に失敗しました。時間をおいて、もう一度お試しください。',
  };

  @override
  String toString() => userMessage;
}
