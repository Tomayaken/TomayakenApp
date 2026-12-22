import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/shelter_map_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/user_registration_screen.dart';
import 'services/user_identity_service.dart';
import 'services/user_registration_service.dart';
import 'services/user_session.dart';
import 'views/disasters/disaster_watch.dart';
import 'views/survey/survey_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final identityService = UserIdentityService(preferences: preferences);
  final session = await UserSession.load(identityService);
  runApp(MyApp(userId: session.userId, session: session));
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.userId = 'test-user',
    this.registrationService,
    this.session,
  });

  final String userId;
  final UserRegistrationService? registrationService;

  /// この端末の利用者。登録済みなら利用者登録を飛ばす。
  /// 端末トークンが使えなくなったら、利用者登録の画面に戻す。
  final UserSession? session;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    widget.session?.onExpired = _handleSessionExpired;
  }

  @override
  void dispose() {
    widget.session?.onExpired = null;
    super.dispose();
  }

  /// 端末トークンが使えなくなった（サーバーで DB を作り直したなど）。
  /// 新しい利用者IDで、利用者登録からやり直してもらう。
  void _handleSessionExpired() {
    _navigatorKey.currentState?.pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: _buildRegistration),
      (_) => false,
    );
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(content: Text('登録情報が無効になりました。もう一度登録してください。')),
    );
  }

  Widget _buildRegistration(BuildContext context) {
    final session = widget.session;
    final registrationService =
        widget.registrationService ??
        UserRegistrationService(client: session?.client());
    return UserRegistrationScreen(
      userId: session?.userId ?? widget.userId,
      registrationService: registrationService,
      isEditing: false,
      nextScreenBuilder: (nextContext) {
        // 登録が成功したときだけ、この画面に進む
        session?.markRegistered();
        return _buildAfterRegistration(
          nextContext,
          userId: session?.userId ?? widget.userId,
          session: session,
          registrationService: registrationService,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final registered = widget.session?.isRegistered ?? false;
    return MaterialApp(
      title: '避難所ナビ',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563A6)),
        scaffoldBackgroundColor: const Color(0xFFF4F6F9),
      ),
      home: SplashScreen(
        // 登録済みなら利用者登録だけを飛ばし、登録した直後と同じ画面に進む
        nextScreenBuilder: registered
            ? (context) => _buildAfterRegistration(
                context,
                userId: widget.session?.userId ?? widget.userId,
                session: widget.session,
                registrationService:
                    widget.registrationService ??
                    UserRegistrationService(client: widget.session?.client()),
              )
            : _buildRegistration,
      ),
    );
  }
}

/// 利用者登録のあとの画面。アンケートを表示しながら災害を監視する。
Widget _buildAfterRegistration(
  BuildContext context, {
  required String userId,
  required UserSession? session,
  required UserRegistrationService registrationService,
}) {
  return DisasterWatch(
    child: SurveyPage(
      nextScreenBuilder: _buildShelterMapScreen,
      onEditUserAttributes: () async {
        final updated = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => UserRegistrationScreen(
              userId: userId,
              registrationService: registrationService,
              isEditing: true,
              nextScreenBuilder: (_) => _buildAfterRegistration(
                context,
                userId: userId,
                session: session,
                registrationService: registrationService,
              ),
            ),
          ),
        );
        if (updated == true && context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('本人属性を保存しました。')));
        }
      },
    ),
  );
}

Widget _buildShelterMapScreen(BuildContext context) {
  return const ShelterMapScreen();
}
