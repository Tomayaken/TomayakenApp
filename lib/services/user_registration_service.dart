import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/user_attributes.dart';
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

  Future<UserAttributes> getUserAttributes({required String userId}) async {
    final response = await _client
        .get(
          _apiConfig.endpoint('/me/household'),
          headers: {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }

    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map<String, dynamic> || body['members'] is! List) {
      throw const FormatException('Expected household members response');
    }
    final member = (body['members'] as List)
        .whereType<Map<String, dynamic>>()
        .where((value) => value['id'] == userId)
        .firstOrNull;
    if (member == null) {
      throw const FormatException('Current user was not found in household');
    }
    return UserAttributes.fromJson(member);
  }

  Future<void> updateUserAttributes({
    required String userId,
    required String? gender,
    required String? birthYearMonth,
    required List<String>? careNeeds,
    required String? careNeedsOther,
  }) async {
    final response = await _client
        .patch(
          _apiConfig.endpoint('/me/household/members/$userId'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'gender': gender,
            'birthYearMonth': birthYearMonth,
            'careNeeds': careNeeds,
            'careNeedsOther': careNeedsOther,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }
  }

  Future<void> registerUser({
    required String userId,
    required String name,
    String? gender,
    String? birthYearMonth,
    List<String>? careNeeds,
    String? careNeedsOther,
  }) async {
    final deviceToken = await _tokenStorage.read(userId);
    final attributes = <String, dynamic>{'name': name};
    if (gender != null) attributes['gender'] = gender;
    if (birthYearMonth != null) {
      attributes['birthYearMonth'] = birthYearMonth;
    }
    if (careNeeds != null) attributes['careNeeds'] = careNeeds;
    if (careNeedsOther != null) {
      attributes['careNeedsOther'] = careNeedsOther;
    }
    final response = await _client.put(
      _apiConfig.endpoint('/users/$userId'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(attributes),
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
