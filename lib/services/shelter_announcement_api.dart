import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/shelter_announcement.dart';
import 'api_config.dart';
import 'api_exception.dart';

class ShelterAnnouncementApi {
  ShelterAnnouncementApi({
    String? baseUrl,
    ApiConfig? apiConfig,
    http.Client? client,
  }) : _apiConfig = apiConfig ?? ApiConfig(baseUrl: baseUrl),
       _client = client ?? http.Client();

  final ApiConfig _apiConfig;
  final http.Client _client;

  Future<List<ShelterAnnouncement>> fetchAnnouncements(String shelterId) async {
    if (shelterId.trim().isEmpty) {
      throw ArgumentError.value(shelterId, 'shelterId');
    }
    final uri = _apiConfig.endpoint(
      '/shelters/${Uri.encodeComponent(shelterId)}/announcements',
    );
    final response = await _client
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw ApiException.fromResponse(response);
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic> || decoded['items'] is! List) {
      throw const FormatException('Expected announcement items response');
    }
    final announcements = (decoded['items'] as List).map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Expected an announcement object');
      }
      return ShelterAnnouncement.fromJson(item);
    }).toList()..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    return announcements;
  }

  void close() => _client.close();
}
