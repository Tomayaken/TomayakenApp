import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/household_screen.dart';
import 'screens/shelter_map_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/user_registration_screen.dart';
import 'services/location_report_api.dart';
import 'services/location_tracker.dart';
import 'services/shelter_announcement_api.dart';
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

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// 画面を移っても送信を続けるため、アプリ全体で1つだけ持つ。
  LocationTracker? _tracker;
  late final ShelterAnnouncementApi _announcementApi;

  @override
  void initState() {
    super.initState();
    _announcementApi = ShelterAnnouncementApi(client: widget.session?.client());
    final session = widget.session;
    if (session == null) return;
    session.onExpired = _handleSessionExpired;
    final tracker = _tracker = LocationTracker(
      api: LocationReportApi(client: session.client()),
      userId: () => session.userId,
    );
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) didChangeAppLifecycleState(state);
    WidgetsBinding.instance.addObserver(this);
    unawaited(tracker.load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // inactive は許可のダイアログなどで一時的になるだけなので、止めない。
    _tracker?.setForeground(
      state == AppLifecycleState.resumed || state == AppLifecycleState.inactive,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session?.onExpired = null;
    _tracker?.dispose();
    _announcementApi.close();
    super.dispose();
  }

  /// 端末トークンが使えなくなった（サーバーで DB を作り直したなど）。
  /// 新しい利用者IDで、利用者登録からやり直してもらう。
  void _handleSessionExpired() {
    _tracker?.reset();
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
      registeredScreenBuilder: (context, _) {
        session?.markRegistered();
        return _buildAfterRegistration(context);
      },
      nextScreenBuilder: (context) {
        session?.markRegistered();
        return _buildAfterRegistration(context);
      },
    );
  }

  Widget _buildAfterRegistration(BuildContext context) {
    final service =
        widget.registrationService ??
        UserRegistrationService(client: widget.session?.client());
    final userId = widget.session?.userId ?? widget.userId;

    void openHousehold() {
      final navigator = _navigatorKey.currentState;
      if (navigator == null) {
        throw StateError('The root navigator is not available.');
      }
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => HouseholdScreen(service: service, userId: userId),
        ),
      );
    }

    Widget watchDisaster(Widget child) => DisasterWatch(
      tracker: _tracker,
      child: child,
      shelterBuilder: (_, _) => NearbySheltersPage(
        arrivalBuilder: (shelter) => ShelterArrivalPage(
          shelter: shelter,
          registrationService: service,
          userId: userId,
          onStaysChanged: _tracker?.recheck,
          onOpenAnnouncements: () {
            _navigatorKey.currentState?.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => ShelterMapScreen(
                  openHousehold: openHousehold,
                  announcementApi: _announcementApi,
                  initialSelectedShelter: shelter,
                  initialTabIndex: 1,
                ),
              ),
            );
          },
        ),
      ),
    );

    return watchDisaster(
      SurveyPage(
        openHousehold: openHousehold,
        nextScreenBuilder: (context) => watchDisaster(
          ShelterMapScreen(
            openHousehold: openHousehold,
            announcementApi: _announcementApi,
          ),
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
