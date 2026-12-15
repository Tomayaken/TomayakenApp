import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exception.dart';
import 'device_token_storage.dart';

class UserRegistrationService {
  UserRegistrationService({
    http.Client? client,
    Uri? baseUri,
    ApiConfig? apiConfig,
    DeviceTokenStorage tokenStorage = const SecureDeviceTokenStorage(),
  }) : _client = client ?? http.Client(),
       _tokenStorage = tokenStorage,
       _apiConfig = apiConfig ?? ApiConfig(baseUrl: baseUri?.toString());

  final http.Client _client;
  final DeviceTokenStorage _tokenStorage;
  final ApiConfig _apiConfig;

  Future<void> registerUser({
    required String userId,
    required String name,
  }) async {
    final deviceToken = await _tokenStorage.read(userId);
    final response = await _client.put(
      _apiConfig.endpoint('/users/$userId'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name}),
    );

    if (response.statusCode == 201) {
      dynamic body;
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        throw const ApiException(statusCode: 201, code: 'INVALID_RESPONSE');
      }
      if (body is! Map<String, dynamic> ||
          body['deviceToken'] is! String ||
          (body['deviceToken'] as String).isEmpty) {
        throw const ApiException(statusCode: 201, code: 'INVALID_RESPONSE');
      }
      await _tokenStorage.write(userId, body['deviceToken'] as String);
      return;
    }

    if (response.statusCode == 200 && deviceToken != null) return;
    if (response.statusCode == 200) {
      throw const ApiException(statusCode: 200, code: 'INVALID_RESPONSE');
    }

    throw ApiException.fromResponse(response);
  }
}
