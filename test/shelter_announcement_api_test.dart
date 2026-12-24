import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/services/shelter_announcement_api.dart';

void main() {
  test('避難所IDを含む認証可能な一覧APIを呼び、重要度順ではなく投稿日時順に返す', () async {
    late http.Request request;
    final api = ShelterAnnouncementApi(
      baseUrl: 'https://example.com/api/v1',
      client: MockClient((received) async {
        request = received;
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'older',
                'title': '古いお知らせ',
                'body': '本文',
                'publishedAt': '2026-12-23T09:00:00Z',
              },
              {
                'id': 'newer',
                'title': '重要なお知らせ',
                'body': '本文',
                'publishedAt': '2026-12-24T09:00:00Z',
                'expiresAt': '2026-12-25T09:00:00Z',
                'priority': 'important',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final announcements = await api.fetchAnnouncements('shelter-1');

    expect(request.method, 'GET');
    expect(request.url.path, '/api/v1/shelters/shelter-1/announcements');
    expect(request.headers['accept'], 'application/json');
    expect(announcements.map((item) => item.id), ['newer', 'older']);
    expect(announcements.first.isImportant, isTrue);
    expect(announcements.first.expiresAt, isNotNull);
  });

  test('不正なレスポンスを成功扱いしない', () async {
    final api = ShelterAnnouncementApi(
      baseUrl: 'https://example.com',
      client: MockClient(
        (_) async => http.Response('{"items":[{"id":"invalid"}]}', 200),
      ),
    );

    expect(() => api.fetchAnnouncements('shelter-1'), throwsFormatException);
  });

  test('空の避難所IDはリクエストしない', () {
    final api = ShelterAnnouncementApi(
      baseUrl: 'https://example.com',
      client: MockClient((_) async => http.Response('{"items":[]}', 200)),
    );

    expect(() => api.fetchAnnouncements(' '), throwsArgumentError);
  });
}
