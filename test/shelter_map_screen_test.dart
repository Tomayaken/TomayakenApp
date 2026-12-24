import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/models/shelter.dart';
import 'package:tomayaken_app/screens/shelter_map_screen.dart';
import 'package:tomayaken_app/services/shelter_announcement_api.dart';
import 'package:tomayaken_app/services/shelter_service.dart';

class _NoLocation extends LocationService {
  @override
  Future<Position> getCurrentPosition() async =>
      throw const LocationException('位置情報の利用を許可してください。');
}

void main() {
  testWidgets('APIが返した避難所をすべて地図にピン表示する', (tester) async {
    // staging のデモデータと同じIDと座標。
    final items = [
      {
        'id': '01a19fe0-339a-77ad-8adf-2fd52c8110fa',
        'name': '第一小学校',
        'latitude': 35.6812,
        'longitude': 139.7671,
      },
      {
        'id': '01a19fe0-339d-7651-b398-8ae97d2d07cb',
        'name': '中央公民館',
        'latitude': 35.6852,
        'longitude': 139.7528,
      },
      {
        'id': '01a19fe0-339d-7651-b398-8d2c5c80f87c',
        'name': '市民体育館',
        'latitude': 35.6905,
        'longitude': 139.7004,
      },
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: ShelterMapScreen(
          locationService: _NoLocation(),
          shelterService: ShelterService(
            baseUri: Uri.parse('https://example.com'),
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({'items': items}),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    for (final item in items) {
      expect(find.byTooltip(item['name']! as String), findsOneWidget);
    }
  });

  testWidgets('掲示板タブは選択中の避難所のお知らせを表示する', (tester) async {
    const shelter = Shelter(
      id: 'selected-shelter',
      name: '選択中の避難所',
      latitude: 35.0,
      longitude: 139.0,
    );
    var requestCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ShelterMapScreen(
          initialSelectedShelter: shelter,
          initialTabIndex: 1,
          announcementApi: ShelterAnnouncementApi(
            baseUrl: 'https://example.com',
            client: MockClient((request) async {
              requestCount++;
              return http.Response(
                jsonEncode({
                  'items': [
                    {
                      'id': 'notice-1',
                      'title': '避難所からのお知らせ',
                      'body': '受付は体育館入口です。',
                      'publishedAt': '2026-12-24T09:00:00Z',
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requestCount, 1);
    expect(find.text('避難所掲示板'), findsOneWidget);
    expect(find.text('この避難所のお知らせ'), findsNothing);
    expect(find.text('避難所からのお知らせ'), findsNWidgets(2));
    expect(find.text('受付は体育館入口です。'), findsOneWidget);
    expect(find.text('マップ'), findsOneWidget);
    expect(find.text('掲示板'), findsOneWidget);
  });

  testWidgets('地図上で選択した避難所から掲示板へ切り替えられる', (tester) async {
    const shelter = Shelter(
      id: 'selected-shelter',
      name: '選択中の避難所',
      latitude: 35.0,
      longitude: 139.0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ShelterMapScreen(
          initialSelectedShelter: shelter,
          locationService: _NoLocation(),
          shelterService: ShelterService(
            baseUri: Uri.parse('https://example.com'),
            client: MockClient((_) async => http.Response('{"items":[]}', 200)),
          ),
          announcementApi: ShelterAnnouncementApi(
            baseUrl: 'https://example.com',
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({
                  'items': [
                    {
                      'id': 'notice-1',
                      'title': '避難所からのお知らせ',
                      'body': '掲示板への切り替えに成功しました。',
                      'publishedAt': '2026-12-24T09:00:00Z',
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('この避難所のお知らせ'));
    await tester.pump();
    await tester.pump();

    expect(find.text('避難所掲示板'), findsOneWidget);
    expect(find.text('掲示板への切り替えに成功しました。'), findsOneWidget);
  });
}
