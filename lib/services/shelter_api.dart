import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/shelter.dart';
import 'api_config.dart';
import 'api_exception.dart';

class ShelterApi {
  ShelterApi({String? baseUrl, ApiConfig? apiConfig, http.Client? client})
    : _apiConfig = apiConfig ?? ApiConfig(baseUrl: baseUrl),
      _client = client ?? http.Client();

  final ApiConfig _apiConfig;
  final http.Client _client;

  Future<List<Shelter>> nearby({
    required double latitude,
    required double longitude,
  }) async {
    if (!latitude.isFinite ||
        latitude.abs() > 90 ||
        !longitude.isFinite ||
        longitude.abs() > 180) {
      throw ArgumentError('Invalid coordinates');
    }
    // OpenAPI: 緯度・経度と最大20件を指定する（このGETは認証不要）。
    final uri = _apiConfig.endpoint(
      '/shelters/nearby',
      queryParameters: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
        'limit': '20',
      },
    );
    final response = await _client
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map<String, dynamic> || json['items'] is! List) {
      throw const FormatException('Expected shelter items response');
    }
    final shelters = (json['items'] as List).map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Expected a shelter object');
      }
      return Shelter.fromNearbyJson(item);
    }).toList();
    // APIの返却順にかかわらず直線距離の昇順で表示する。満員も除外しない。
    shelters.sort((a, b) => a.distanceMeters!.compareTo(b.distanceMeters!));
    return shelters;
  }

  void close() => _client.close();
}
