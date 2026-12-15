import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/shelter.dart';
import 'api_config.dart';
import 'api_exception.dart';

class ShelterService {
  ShelterService({http.Client? client, Uri? baseUri, ApiConfig? apiConfig})
    : _client = client ?? http.Client(),
      _apiConfig = apiConfig ?? ApiConfig(baseUrl: baseUri?.toString());

  final http.Client _client;
  final ApiConfig _apiConfig;

  Future<List<Shelter>> fetchShelters() async {
    final response = await _client.get(_apiConfig.endpoint('/shelters'));
    _ensureSuccess(response);
    final decoded = jsonDecode(response.body);
    final items = decoded is List
        ? decoded
        : decoded is Map<String, dynamic>
        ? decoded['items'] ?? decoded['shelters']
        : null;
    if (items is! List) {
      throw const ShelterServiceException('避難所一覧の形式が不正です。');
    }
    return items.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const ShelterServiceException('避難所データの形式が不正です。');
      }
      return Shelter.fromJson(item);
    }).toList();
  }

  Future<Shelter> fetchShelter(String shelterId) async {
    final response = await _client.get(
      _apiConfig.endpoint('/shelters/$shelterId'),
    );
    _ensureSuccess(response);
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const ShelterServiceException('避難所詳細の形式が不正です。');
    }
    return Shelter.fromJson(
      decoded['shelter'] is Map<String, dynamic>
          ? decoded['shelter'] as Map<String, dynamic>
          : decoded,
    );
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException.fromResponse(response);
    }
  }
}

class ShelterServiceException implements Exception {
  const ShelterServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
