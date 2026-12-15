import 'dart:convert';

import 'package:http/http.dart' as http;

import 'device_token_storage.dart';
import 'user_identity_service.dart';

class UserRegistrationService {
  UserRegistrationService({
    http.Client? client,
    Uri? baseUri,
    DeviceTokenStorage? tokenStorage,
    UserIdentityService? identityService,
  }) : _client = client ?? http.Client(),
       _tokenStorage = tokenStorage ?? const SecureDeviceTokenStorage(),
       _identityService =
           identityService ??
           UserIdentityService(
             tokenStorage: tokenStorage ?? const SecureDeviceTokenStorage(),
           ),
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
  final UserIdentityService _identityService;
  final Uri _baseUri;

  Future<void> registerUser({
    required String userId,
    required String name,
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
      body: jsonEncode({'name': name}),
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
    if (response.statusCode == 401) {
      await _identityService.invalidate(userId);
    }
    throw UserRegistrationException(
      code:
          errorCode ??
          (response.statusCode == 401
              ? 'UNAUTHORIZED'
              : response.statusCode == 200
              ? 'INVALID_RESPONSE'
              : null),
      message: errorMessage ?? '利用者登録に失敗しました。',
      statusCode: response.statusCode,
    );
  }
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
