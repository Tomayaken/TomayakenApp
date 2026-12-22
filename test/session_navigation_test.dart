import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/main.dart';
import 'package:tomayaken_app/screens/user_registration_screen.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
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

  testWidgets('マップ画面の世帯ボタンはアンケート遷移後も動作する', (tester) async {
    final session = (await tester.runAsync(_registeredSession))!;
    await tester.pumpWidget(MyApp(session: session));
    await _passSplash(tester);
    await tester.scrollUntilVisible(
      find.text('送信'),
      500,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.tap(find.text('送信'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('避難所マップ'), findsOneWidget);

    await tester.tap(find.byTooltip('世帯メンバー'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('世帯メンバー'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
