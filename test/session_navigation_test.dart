import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/main.dart';
import 'package:tomayaken_app/screens/user_registration_screen.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';
import 'package:tomayaken_app/services/user_session.dart';
import 'package:tomayaken_app/views/disasters/disaster_watch.dart';
import 'package:tomayaken_app/views/survey/survey_page.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {};

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }
}

Future<UserSession> _registeredSession() async {
  SharedPreferences.setMockInitialValues({'user_id': 'saved-user'});
  final identity = UserIdentityService(
    preferences: await SharedPreferences.getInstance(),
    tokenStorage: _MemoryDeviceTokenStorage()
      ..tokens['saved-user'] = 'saved-token',
  );
  return UserSession.load(identity);
}

Future<void> _passSplash(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('登録済みなら、利用者登録を飛ばしてアンケート（災害の監視つき）へ進む', (tester) async {
    final session = await tester.runAsync(_registeredSession);
    await tester.pumpWidget(MyApp(session: session));
    await _passSplash(tester);

    expect(find.byType(SurveyPage), findsOneWidget);
    expect(find.byType(DisasterWatch), findsOneWidget);
    expect(find.byType(UserRegistrationScreen), findsNothing);
  });

  testWidgets('登録済み利用者はアンケートから本人属性を編集できる', (tester) async {
    final session = (await tester.runAsync(_registeredSession))!;
    late http.Request updateRequest;
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'id': 'household-id',
              'members': [
                {
                  'id': 'saved-user',
                  'name': '山田太郎',
                  'gender': 'female',
                  'birthYearMonth': '1990-05',
                  'careNeeds': ['mobility'],
                  'careNeedsOther': null,
                },
              ],
            }),
          ),
          200,
        );
      }
      updateRequest = request;
      return http.Response('{}', 200);
    });
    final registrationService = UserRegistrationService(
      client: client,
      baseUri: Uri.parse('https://example.com'),
      tokenStorage: _MemoryDeviceTokenStorage(),
    );

    await tester.pumpWidget(
      MyApp(session: session, registrationService: registrationService),
    );
    await _passSplash(tester);
    await tester.tap(find.byTooltip('本人属性を編集'));
    await tester.pumpAndSettle();

    expect(find.text('本人属性の編集'), findsOneWidget);
    expect(find.text('名前'), findsNothing);
    expect(find.text('女性'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.ancestor(
              of: find.text('歩行が困難・車いす'),
              matching: find.byType(CheckboxListTile),
            ),
          )
          .value,
      isTrue,
    );

    await tester.scrollUntilVisible(
      find.text('保存'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(updateRequest.method, 'PATCH');
    expect(updateRequest.url.path, '/api/v1/me/household/members/saved-user');
    expect(jsonDecode(updateRequest.body), {
      'gender': 'female',
      'birthYearMonth': '1990-05',
      'careNeeds': ['mobility'],
      'careNeedsOther': null,
    });
    expect(find.byType(SurveyPage), findsOneWidget);
    client.close();
  });

  testWidgets('端末トークンが使えなくなったら、新しいIDで利用者登録に戻る', (tester) async {
    final session = (await tester.runAsync(_registeredSession))!;
    await tester.pumpWidget(MyApp(session: session));
    await _passSplash(tester);
    expect(find.byType(SurveyPage), findsOneWidget);

    await tester.runAsync(session.expire);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(UserRegistrationScreen), findsOneWidget);
    expect(find.byType(SurveyPage), findsNothing);
    expect(find.text('登録情報が無効になりました。もう一度登録してください。'), findsOneWidget);
    final screen = tester.widget<UserRegistrationScreen>(
      find.byType(UserRegistrationScreen),
    );
    expect(screen.userId, session.userId);
    expect(screen.userId, isNot('saved-user'));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse);
  });
}
