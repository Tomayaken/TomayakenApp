import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/active_disaster.dart';
import 'api_config.dart';
import 'api_exception.dart';

class DisasterApi {
  DisasterApi({String? baseUrl, ApiConfig? apiConfig, http.Client? client})
    : _apiConfig = apiConfig ?? ApiConfig(baseUrl: baseUrl),
      _client = client ?? http.Client();

  final ApiConfig _apiConfig;
  final http.Client _client;

  Future<ActiveDisaster?> active() async {
    // OpenAPI: このGETは認証不要。管理者の災害開始APIは呼び出さない。
    final response = await _client
        .get(
          _apiConfig.endpoint('/disasters/active'),
          headers: {'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }
    return ActiveDisaster.fromResponse(
      jsonDecode(utf8.decode(response.bodyBytes)),
    );
  }

  void close() => _client.close();
}
