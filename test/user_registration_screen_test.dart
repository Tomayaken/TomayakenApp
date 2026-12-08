import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/screens/user_registration_screen.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  @override
  Future<String?> read(String userId) async => null;

  @override
  Future<void> write(String userId, String token) async {}
}

void main() {
  testWidgets('INVALID_REQUESTはサーバーの開発者向けメッセージを表示しない', (tester) async {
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
          registrationService: UserRegistrationService(
            client: client,
            baseUri: Uri.parse('https://example.com'),
            tokenStorage: _MemoryDeviceTokenStorage(),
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
}
