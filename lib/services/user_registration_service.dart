import 'dart:convert';

import 'package:http/http.dart' as http;

import 'device_token_storage.dart';

class UserRegistrationService {
  UserRegistrationService({
    http.Client? client,
    Uri? baseUri,
    DeviceTokenStorage tokenStorage = const SecureDeviceTokenStorage(),
  }) : _client = client ?? http.Client(),
       _tokenStorage = tokenStorage,
       _baseUri =
           baseUri ??
           Uri.parse(
             const String.fromEnvironment(
               'API_BASE_URL',
               defaultValue:
                   'https://tomayaken-backend-staging.fuyu28.workers.dev/api/v1',
             ),
           );

  final http.Client _client;
  final DeviceTokenStorage _tokenStorage;
  final Uri _baseUri;

  Future<Map<String, dynamic>> householdRequest(
    String userId,
    String method, {
    String? memberId,
    Map<String, Object?>? data,
  }) {
    final suffix = switch (method) {
      'GET' => '',
      'POST' => '/members',
      _ => '/members/${Uri.encodeComponent(memberId!)}',
    };
    return _authenticatedRequest(userId, method, '/me/household$suffix', data);
  }

  Future<Map<String, dynamic>> currentCheckIns(String userId) =>
      _authenticatedRequest(userId, 'GET', '/me/checkins', null);

  Future<void> checkIn(
    String userId,
    String shelterId,
    List<String> memberIds,
  ) async {
    await _authenticatedRequest(
      userId,
      'POST',
      '/shelters/${Uri.encodeComponent(shelterId)}/checkins',
      {'userIds': memberIds},
    );
  }

  Future<void> checkOut(String userId, String checkInId) async {
    await _authenticatedRequest(
      userId,
      'POST',
      '/checkins/${Uri.encodeComponent(checkInId)}/checkout',
      null,
    );
  }

  Future<Map<String, dynamic>> _authenticatedRequest(
    String userId,
    String method,
    String endpoint,
    Map<String, Object?>? data,
  ) async {
    final token = await _tokenStorage.read(userId);
    if (token == null || token.isEmpty) {
      throw const HouseholdException('UNAUTHORIZED');
    }
    final path = _baseUri.path.replaceAll(RegExp(r'/$'), '');
    final base = path.endsWith('/api/v1') ? path : '$path/api/v1';
    final request = http.Request(
      method,
      _baseUri.replace(path: '$base$endpoint'),
    )..headers['Authorization'] = 'Bearer $token';
    if (data != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(data);
    }
    final response = await (() async {
      return http.Response.fromStream(await _client.send(request));
    })().timeout(const Duration(seconds: 15));
    if (response.statusCode == 401) {
      throw const HouseholdException('UNAUTHORIZED');
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map<String, dynamic>) throw const FormatException();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = json['error'];
      throw HouseholdException(error is Map ? error['code'] as String? : null);
    }
    return json;
  }

  Future<void> registerUser({
    required String userId,
    required String name,
    Map<String, Object> attributes = const {},
  }) async {
    final apiBasePath = _baseUri.path.replaceAll(RegExp(r'/$'), '');
    final apiBaseUri = apiBasePath.endsWith('/api/v1')
        ? _baseUri
        : _baseUri.replace(path: '$apiBasePath/api/v1');
    final endpoint = _baseUri.replace(
      path: '${apiBaseUri.path.replaceAll(RegExp(r'/$'), '')}/users/$userId',
    );

    final headers = <String, String>{'Content-Type': 'application/json'};
    final deviceToken = await _tokenStorage.read(userId);
    if (deviceToken != null) {
      headers['Authorization'] = 'Bearer $deviceToken';
    }

    final response = await _client.put(
      endpoint,
      headers: headers,
      body: jsonEncode({...attributes, 'name': name}),
    );

    if (response.statusCode == 201) {
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic> ||
          body['deviceToken'] is! String ||
          (body['deviceToken'] as String).isEmpty) {
        throw const UserRegistrationException(
          code: 'INVALID_RESPONSE',
          message: '登録情報を保存できませんでした。もう一度お試しください。',
          statusCode: 201,
        );
      }
      await _tokenStorage.write(userId, body['deviceToken'] as String);
      return;
    }

    if (response.statusCode == 200 && deviceToken != null) return;

    String? errorCode;
    String? errorMessage;
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) {
        final error = body['error'];
        if (error is Map<String, dynamic>) {
          final code = error['code'];
          final message = error['message'];
          if (code is String) errorCode = code;
          if (message is String) errorMessage = message;
        }
      }
    } on FormatException {
      // Fall back to the HTTP status when the server response is not JSON.
    }
    throw UserRegistrationException(
      code:
          errorCode ?? (response.statusCode == 200 ? 'INVALID_RESPONSE' : null),
      message: errorMessage ?? '利用者登録に失敗しました。',
      statusCode: response.statusCode,
    );
  }
}

class HouseholdException implements Exception {
  const HouseholdException(this.code);
  final String? code;
}

class UserRegistrationException implements Exception {
  const UserRegistrationException({
    required this.code,
    required this.message,
    required this.statusCode,
  });

  final String? code;
  final String message;
  final int statusCode;

  @override
  String toString() => code == null ? message : '$code: $message';
}
