import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/screens/household_screen.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {'user-id': 'saved-token'};

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }
}

Map<String, Object?> _member(
  String id,
  String name, {
  bool hasDevice = false,
}) => {
  'id': id,
  'name': name,
  'hasDevice': hasDevice,
  'gender': null,
  'birthYearMonth': null,
  'careNeeds': null,
  'careNeedsOther': null,
  'ageGroup': null,
};

http.Response _jsonResponse(Object body, int statusCode) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  statusCode,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('API接続先が未設定なら具体的な設定エラーを表示する', (tester) async {
    var requestSent = false;
    final client = MockClient((_) async {
      requestSent = true;
      return _jsonResponse({'id': 'household-id', 'members': []}, 200);
    });
    final service = UserRegistrationService(
      client: client,
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdScreen(service: service, userId: 'user-id'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('API接続先が設定されていません。API_BASE_URLを確認してください。'),
      findsOneWidget,
    );
    expect(requestSent, isFalse);
    client.close();
  });

  testWidgets('家族を追加・編集・削除し、返却された世帯一覧を表示する', (tester) async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return switch (request.method) {
        'GET' => _jsonResponse({
          'id': 'household-id',
          'members': [
            _member('user-id', '本人', hasDevice: true),
            _member('family-id', '家族'),
            _member('device-id', '別端末の家族', hasDevice: true),
          ],
        }, 200),
        'POST' => _jsonResponse(_member('new-family-id', '追加する家族'), 201),
        'PATCH' => _jsonResponse(_member('new-family-id', '編集した家族'), 200),
        'DELETE' => _jsonResponse({
          'id': 'household-id',
          'members': [
            _member('user-id', '本人', hasDevice: true),
            _member('device-id', '別端末の家族', hasDevice: true),
          ],
        }, 200),
        _ => throw StateError('Unexpected method: ${request.method}'),
      };
    });
    final service = UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdScreen(service: service, userId: 'user-id'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本人'), findsNWidgets(2));
    expect(find.text('家族'), findsOneWidget);
    expect(find.byTooltip('世帯から外す'), findsOneWidget);

    await tester.tap(find.text('追加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '追加する家族');
    await tester.tap(find.text('配慮は不要'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('追加する家族'), findsOneWidget);
    expect(requests[1].method, 'POST');
    expect(requests[1].url.path, '/api/v1/me/household/members');
    expect(jsonDecode(requests[1].body), {
      'name': '追加する家族',
      'careNeeds': <String>[],
    });

    await tester.tap(find.text('追加する家族'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '編集した家族');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('女性').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('編集した家族'), findsOneWidget);
    expect(requests[2].method, 'PATCH');
    expect(requests[2].url.path, '/api/v1/me/household/members/new-family-id');
    expect(jsonDecode(requests[2].body), {
      'name': '編集した家族',
      'gender': 'female',
      'birthYearMonth': null,
      'careNeeds': null,
    });

    final addedMemberRow = find.ancestor(
      of: find.text('編集した家族'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: addedMemberRow, matching: find.byTooltip('世帯から外す')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('外す'));
    await tester.pumpAndSettle();

    expect(requests[3].method, 'DELETE');
    expect(requests[3].url.path, '/api/v1/me/household/members/new-family-id');
    expect(find.text('編集した家族'), findsNothing);
    expect(find.text('別端末の家族'), findsOneWidget);
    expect(find.byTooltip('世帯から外す'), findsNothing);
    client.close();
  });

  testWidgets('滞在中メンバーの削除が拒否されたらチェックアウトを案内し、一覧に残す', (tester) async {
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return _jsonResponse({
          'id': 'household-id',
          'members': [
            _member('user-id', '本人', hasDevice: true),
            _member('family-id', '滞在中の家族'),
          ],
        }, 200);
      }
      return _jsonResponse({
        'error': {
          'code': 'MEMBER_CHECKED_IN',
          'message': 'Member is checked in.',
        },
      }, 409);
    });
    final service = UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdScreen(service: service, userId: 'user-id'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('世帯から外す'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('外す'));
    await tester.pumpAndSettle();

    expect(find.text('滞在中の家族'), findsOneWidget);
    expect(find.text('避難所に滞在中です。先にチェックアウトしてください。'), findsOneWidget);
    client.close();
  });
}
