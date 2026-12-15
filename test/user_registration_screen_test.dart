import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/screens/user_registration_screen.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';
import 'package:tomayaken_app/services/user_id_storage.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {};

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }

  @override
  Future<void> delete(String userId) async {
    tokens.remove(userId);
  }
}

class _MemoryUserIdStorage implements UserIdStorage {
  String? userId;

  @override
  Future<String?> read() async => userId;

  @override
  Future<void> write(String userId) async {
    this.userId = userId;
  }

  @override
  Future<void> delete() async {
    userId = null;
  }
}

void main() {
  testWidgets('INVALID_REQUESTはサーバーの開発者向けメッセージを表示しない', (tester) async {
    final tokenStorage = _MemoryDeviceTokenStorage();
    final identityService = UserIdentityService(
      userIdStorage: _MemoryUserIdStorage(),
      tokenStorage: tokenStorage,
    );
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'INVALID_REQUEST',
            'message': 'Developer-only server message.',
          },
        }),
        400,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: UserRegistrationScreen(
          userId: 'user-id',
          identityService: identityService,
          registrationService: UserRegistrationService(
            client: client,
            baseUri: Uri.parse('https://example.com'),
            tokenStorage: tokenStorage,
            identityService: identityService,
          ),
          nextScreenBuilder: (_) => const SizedBox.shrink(),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), '山田太郎');
    await tester.tap(find.text('登録して次へ'));
    await tester.pumpAndSettle();

    expect(find.text('入力内容を確認してください。'), findsOneWidget);
    expect(find.text('Developer-only server message.'), findsNothing);
    client.close();
  });

  testWidgets('401後は新しい利用者IDで登録をやり直す', (tester) async {
    final userIdStorage = _MemoryUserIdStorage()..userId = 'expired-user-id';
    final tokenStorage = _MemoryDeviceTokenStorage()
      ..tokens['expired-user-id'] = 'expired-token';
    final identityService = UserIdentityService(
      userIdStorage: userIdStorage,
      tokenStorage: tokenStorage,
    );
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (requests.length == 1) {
        return http.Response(
          jsonEncode({
            'error': {'code': 'UNAUTHORIZED', 'message': 'Unauthorized'},
          }),
          401,
        );
      }
      return http.Response(jsonEncode({'deviceToken': 'new-token'}), 201);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: UserRegistrationScreen(
          userId: 'expired-user-id',
          identityService: identityService,
          registrationService: UserRegistrationService(
            client: client,
            baseUri: Uri.parse('https://example.com'),
            tokenStorage: tokenStorage,
            identityService: identityService,
          ),
          nextScreenBuilder: (_) => const Scaffold(body: Text('次の画面')),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), '山田太郎');
    await tester.tap(find.text('登録して次へ'));
    await tester.pumpAndSettle();

    final newUserId = userIdStorage.userId;
    expect(newUserId, isNotNull);
    expect(newUserId, isNot('expired-user-id'));
    expect(tokenStorage.tokens, isEmpty);
    expect(find.textContaining('新しい利用者IDで登録をやり直してください。'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '山田太郎');
    await tester.tap(find.text('登録して次へ'));
    await tester.pumpAndSettle();

    expect(requests, hasLength(2));
    expect(requests.first.url.path, endsWith('/users/expired-user-id'));
    expect(requests.first.headers['authorization'], 'Bearer expired-token');
    expect(requests.last.url.path, endsWith('/users/$newUserId'));
    expect(requests.last.headers.containsKey('authorization'), isFalse);
    expect(tokenStorage.tokens[newUserId], 'new-token');
    expect(find.text('次の画面'), findsOneWidget);
    client.close();
  });
}
