import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/household_screen.dart';
import 'screens/shelter_map_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/user_registration_screen.dart';
import 'services/user_identity_service.dart';
import 'services/user_registration_service.dart';
import 'services/user_session.dart';
import 'views/disasters/disaster_watch.dart';
import 'views/shelters/nearby_shelters_page.dart';
import 'views/shelters/shelter_arrival_page.dart';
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
    return UserRegistrationScreen(
      userId: session?.userId ?? widget.userId,
      registrationService:
          widget.registrationService ??
          UserRegistrationService(client: session?.client()),
      registeredScreenBuilder: (context, name) {
        session?.markRegistered();
        return _buildAfterRegistration(context, name: name);
      },
      nextScreenBuilder: (_) {
        session?.markRegistered();
        return _buildAfterRegistration(context);
      },
    );
  }

  Widget _buildAfterRegistration(BuildContext context, {String? name}) {
    final service =
        widget.registrationService ??
        UserRegistrationService(client: widget.session?.client());
    final userId = widget.session?.userId ?? widget.userId;

    Widget watchDisaster(Widget child) => DisasterWatch(
      child: child,
      shelterBuilder: (_, _) => NearbySheltersPage(
        arrivalBuilder: (shelter) => ShelterArrivalPage(
          shelter: shelter,
          registrationService: service,
          userId: userId,
        ),
      ),
    );

    void openHousehold() {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => HouseholdScreen(service: service, userId: userId),
        ),
      );
    }

    return watchDisaster(
      SurveyPage(
        openHousehold: openHousehold,
        nextScreenBuilder: (context) => watchDisaster(
          ShelterMapScreen(openHousehold: openHousehold),
        ),
        saveAttributes: name == null
            ? null
            : (attributes) => service.registerUser(
                userId: userId,
                name: name,
                attributes: attributes,
              ),
      ),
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
        nextScreenBuilder: registered
            ? _buildAfterRegistration
            : _buildRegistration,
      ),
    );
  }
}
