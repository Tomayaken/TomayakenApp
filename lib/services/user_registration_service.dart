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
    final request = http.Request(method, _apiConfig.endpoint(endpoint))
      ..headers['Authorization'] = 'Bearer $token';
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
      if (error is! Map) throw const HouseholdException(null);
      throw HouseholdException(
        error['code'] as String?,
        details: error['details'],
      );
    }
    return json;
  }

  Future<void> registerUser({
    required String userId,
    required String name,
    Map<String, Object> attributes = const {},
  }) async {
    final deviceToken = await _tokenStorage.read(userId);
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (deviceToken != null) {
      headers['Authorization'] = 'Bearer $deviceToken';
    }
    final response = await _client.put(
      _apiConfig.endpoint('/users/$userId'),
      headers: headers,
      body: jsonEncode({...attributes, 'name': name}),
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

/// 別の避難所に滞在中のため、チェックインできなかった人とその滞在先。
typedef CheckInConflict = ({
  String userId,
  String checkInId,
  String shelterName,
});

class HouseholdException implements Exception {
  const HouseholdException(this.code, {this.details});
  final String? code;
  final Object? details;

  /// `ALREADY_CHECKED_IN` の `details.conflicts`。
  /// 形式が違うものが1件でもあれば、一部だけを移動させないよう空にする。
  List<CheckInConflict> get checkInConflicts {
    final details = this.details;
    final items = details is Map ? details['conflicts'] : null;
    if (code != 'ALREADY_CHECKED_IN' || items is! List) return const [];
    final conflicts = <CheckInConflict>[];
    for (final item in items) {
      if (item case {
        'userId': final String userId,
        'checkinId': final String checkInId,
        'shelter': {'name': final String shelterName},
      }) {
        conflicts.add((
          userId: userId,
          checkInId: checkInId,
          shelterName: shelterName,
        ));
      } else {
        return const [];
      }
    }
    return conflicts;
  }
}
