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
  testWidgets('属性未入力でも名前だけで登録できる', (tester) async {
    late http.Request request;
    final client = MockClient((receivedRequest) async {
      request = receivedRequest;
      return http.Response(jsonEncode({'deviceToken': 'device-token'}), 201);
    });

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

    await tester.enterText(find.byType(TextFormField).first, '山田太郎');
    await tester.scrollUntilVisible(
      find.text('登録して次へ'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('登録して次へ'));
    await tester.pumpAndSettle();

    expect(jsonDecode(request.body), {'name': '山田太郎'});
    client.close();
  });

  testWidgets('その他を選択すると自由記述欄が表示され、解除すると消える', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: UserRegistrationScreen(
          userId: 'user-id',
          registrationService: UserRegistrationService(
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({'deviceToken': 'device-token'}),
                201,
              ),
            ),
            baseUri: Uri.parse('https://example.com'),
            tokenStorage: _MemoryDeviceTokenStorage(),
          ),
          nextScreenBuilder: (_) => const SizedBox.shrink(),
        ),
      ),
    );

    expect(find.text('その他の配慮'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('careNeed_other')),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('careNeed_other')));
    await tester.pump();
    expect(find.text('その他の配慮'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('careNeed_other')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('careNeed_other')));
    await tester.pump();
    expect(find.text('その他の配慮'), findsNothing);
  });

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
    await tester.scrollUntilVisible(
      find.text('登録して次へ'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('登録して次へ'));
    await tester.pumpAndSettle();

    expect(find.text('入力内容を確認してください。'), findsOneWidget);
    expect(find.text('Developer-only server message.'), findsNothing);
    client.close();
  });
}
