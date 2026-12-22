import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/services/api_config.dart';
import 'package:tomayaken_app/services/background_execution.dart';
import 'package:tomayaken_app/services/current_location_service.dart';
import 'package:tomayaken_app/services/location_report_api.dart';
import 'package:tomayaken_app/services/location_tracker.dart';
import 'package:tomayaken_app/views/disasters/location_sharing_tile.dart';

const _consentKey = 'location_sharing_consent_user_id';
final _start = DateTime.utc(2026, 12, 22, 3);

class _Location implements TrackingLocationService {
  _Location(this.now);
  final DateTime Function() now;
  int calls = 0;
  int permissionRequests = 0;
  LocationProblem? failure;
  Completer<void>? pending;

  @override
  Future<void> requestPermission() async {
    permissionRequests++;
    if (failure != null) throw LocationFailure(failure!);
  }

  @override
  Future<Coordinates> locateForTracking() async {
    calls++;
    await pending?.future;
    if (failure != null) throw LocationFailure(failure!);
    return Coordinates(
      35,
      139,
      accuracyMeters: 12,
      timestamp: now(),
      speed: -1,
      heading: 42,
      isMocked: false,
    );
  }

  @override
  Future<bool> openSettings(LocationProblem problem) async => true;
}

class _Background implements BackgroundExecution {
  @override
  bool isSupported = false;
  bool canStart = true;
  bool running = false;
  int starts = 0;
  int notificationRequests = 0;
  Completer<void>? pending;

  @override
  Future<void> requestNotificationPermission() async => notificationRequests++;

  @override
  Future<bool> start() async {
    starts++;
    await pending?.future;
    return running = canStart;
  }

  @override
  Future<void> stop() async => running = false;
}

class _Backend {
  bool checkedIn = false;
  bool tracking = true;
  bool offline = false;
  int postStatus = 200;
  int checkInRequests = 0;
  final posts = <List<dynamic>>[];

  Future<http.Response> handle(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    // pump の途中で呼ばれるため、ここでは expect を使えない。
    // 想定外の宛先は 404 にして、送信できていないことで検出する。
    final target = '${request.method} ${request.url.path}';
    if (target == 'GET /api/v1/me/checkins') {
      checkInRequests++;
      return http.Response(
        jsonEncode({
          'items': [
            // 家族の滞在状態を、本人のものと取り違えない。
            {
              'user': {'id': 'family', 'name': 'B'},
              'checkin': checkedIn ? null : {'id': 'c1'},
            },
            {
              'user': {'id': 'me', 'name': 'A'},
              'checkin': checkedIn ? {'id': 'c2'} : null,
            },
          ],
        }),
        200,
      );
    }
    if (target != 'POST /api/v1/me/locations') return http.Response('', 404);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    posts.add(body['points'] as List);
    return http.Response(
      jsonEncode({'tracking': tracking, 'acceptedCount': 1}),
      postStatus,
    );
  }
}

void main() {
  late _Backend backend;
  late _Location location;
  late _Background background;
  late LocationTracker tracker;
  late DateTime now;
  late String userId;

  setUp(() {
    SharedPreferences.setMockInitialValues({_consentKey: 'me'});
    now = _start;
    userId = 'me';
    backend = _Backend();
    location = _Location(() => now);
    background = _Background();
  });

  LocationTracker create() => LocationTracker(
    api: LocationReportApi(
      client: MockClient(backend.handle),
      apiConfig: const ApiConfig(baseUrl: 'https://example.test'),
    ),
    userId: () => userId,
    location: location,
    background: background,
    now: () => now,
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  }

  Future<void> start(WidgetTester tester, {bool disaster = true}) async {
    tracker = create();
    addTearDown(tracker.dispose);
    await tracker.load();
    if (disaster) tracker.updateDisaster('d1');
    await settle(tester);
  }

  Future<void> next(WidgetTester tester) async {
    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(minutes: 2));
    await settle(tester);
  }

  /// テスト終了前の検査で、残ったタイマーを検出されないようにする。
  Future<void> stop(WidgetTester tester) async {
    tracker.setForeground(false);
    await settle(tester);
  }

  testWidgets('条件を満たす間、2分おきに測位時刻つきで送る', (tester) async {
    await start(tester);
    expect(backend.posts, hasLength(1));
    expect(backend.posts.single.single, {
      'latitude': 35,
      'longitude': 139,
      'accuracy': 12,
      'heading': 42,
      'isMocked': false,
      'recordedAt': '2026-12-22T03:00:00.000Z',
    });
    await tester.pump(const Duration(seconds: 119));
    expect(backend.posts, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(backend.posts, hasLength(2));
    expect(location.permissionRequests, 0);
    await stop(tester);
  });

  testWidgets('同意していなければ、測位も通信もしない', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await start(tester);
    await next(tester);
    expect(location.calls, 0);
    expect(backend.checkInRequests, 0);
    expect(backend.posts, isEmpty);
  });

  testWidgets('別の利用者の同意は引き継がない', (tester) async {
    SharedPreferences.setMockInitialValues({_consentKey: 'someone-else'});
    await start(tester);
    expect(tracker.consented, isFalse);
    expect(location.calls, 0);
  });

  testWidgets('災害がない間と、終了した後は送らない', (tester) async {
    await start(tester, disaster: false);
    await next(tester);
    expect(location.calls, 0);
    tracker.updateDisaster('d1');
    await settle(tester);
    expect(backend.posts, hasLength(1));
    tracker.updateDisaster(null);
    await next(tester);
    expect(backend.posts, hasLength(1));
  });

  testWidgets('同意をOFFにすると止まり、保存した同意も消える', (tester) async {
    await start(tester);
    await tracker.setConsent(false);
    await next(tester);
    expect(backend.posts, hasLength(1));
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString(_consentKey), isNull);
  });

  testWidgets('測位中に同意をOFFにしたら、その位置は送らない', (tester) async {
    location.pending = Completer<void>();
    await start(tester);
    expect(location.calls, 1);
    await tracker.setConsent(false);
    location.pending!.complete();
    await settle(tester);
    expect(backend.posts, isEmpty);
  });

  testWidgets('滞在中は測位せず、チェックアウト後の再確認で始める', (tester) async {
    backend.checkedIn = true;
    await start(tester);
    await next(tester);
    expect(tracker.halted, isTrue);
    expect(location.calls, 0);
    expect(backend.checkInRequests, 1);
    backend.checkedIn = false;
    tracker.recheck();
    await settle(tester);
    expect(backend.posts, hasLength(1));
    await stop(tester);
  });

  testWidgets('チェックインすると止まる', (tester) async {
    await start(tester);
    backend.checkedIn = true;
    tracker.recheck();
    await settle(tester);
    await next(tester);
    expect(tracker.halted, isTrue);
    expect(backend.posts, hasLength(1));
  });

  testWidgets('tracking: false が返ったら止まる', (tester) async {
    backend.tracking = false;
    await start(tester);
    expect(tracker.halted, isTrue);
    await next(tester);
    await next(tester);
    expect(backend.posts, hasLength(1));
    expect(location.calls, 1);
  });

  testWidgets('背景では止まり、復帰すると再開する', (tester) async {
    await start(tester);
    tracker.setForeground(false);
    await next(tester);
    expect(location.calls, 1);
    tracker.setForeground(true);
    await settle(tester);
    expect(backend.posts, hasLength(2));
    await stop(tester);
  });

  testWidgets('送れなかった点を、復帰時にまとめて送る', (tester) async {
    await start(tester);
    backend.offline = true;
    await next(tester);
    await next(tester);
    expect(tracker.sendFailed, isTrue);
    backend.offline = false;
    await next(tester);
    expect(backend.posts, hasLength(2));
    expect(backend.posts.last, hasLength(3));
    expect(tracker.sendFailed, isFalse);
    await next(tester);
    expect(backend.posts.last, hasLength(1));
    await stop(tester);
  });

  testWidgets('滞在状態を確認できるまで、点を送らずに残す', (tester) async {
    backend.offline = true;
    await start(tester);
    expect(location.calls, 1);
    backend.offline = false;
    await next(tester);
    expect(backend.posts.single, hasLength(2));
    await stop(tester);
  });

  testWidgets('60分より古い点は送り直さない', (tester) async {
    await start(tester);
    backend.offline = true;
    for (var i = 0; i < 40; i++) {
      await next(tester);
    }
    backend.offline = false;
    await next(tester);
    final points = backend.posts.last;
    expect(points, hasLength(31));
    expect(
      DateTime.parse((points.first as Map)['recordedAt'] as String),
      now.subtract(const Duration(minutes: 60)),
    );
    await stop(tester);
  });

  testWidgets('内容が不正（400）なら捨て、サーバーの障害なら残す', (tester) async {
    backend.postStatus = 400;
    await start(tester);
    backend.postStatus = 500;
    await next(tester);
    expect(backend.posts.last, hasLength(1));
    backend.postStatus = 200;
    await next(tester);
    expect(backend.posts.last, hasLength(2));
    await stop(tester);
  });

  testWidgets('利用者が切り替わったら止め、同意も取り直す', (tester) async {
    await start(tester);
    userId = 'new-user';
    tracker.reset();
    tracker.updateDisaster('d1');
    await next(tester);
    expect(tracker.consented, isFalse);
    expect(backend.posts, hasLength(1));
  });

  group('画面を閉じている間の送信', () {
    setUp(() => background.isSupported = true);

    testWidgets('表示中に始めておき、画面を閉じても送り続ける', (tester) async {
      await start(tester);
      expect(background.running, isTrue);
      tracker.setForeground(false);
      await next(tester);
      await next(tester);
      expect(backend.posts, hasLength(3));
      tracker.setForeground(true);
      await settle(tester);
      expect(background.starts, 1);
      await tracker.setConsent(false);
      expect(background.running, isFalse);
    });

    testWidgets('背景で tracking: false が返ったら、常駐も止める', (tester) async {
      await start(tester);
      tracker.setForeground(false);
      backend.tracking = false;
      await next(tester);
      expect(background.running, isFalse);
      await next(tester);
      expect(backend.posts, hasLength(2));
    });

    testWidgets('災害の終了・チェックイン・利用者の切り替えで常駐を止める', (tester) async {
      await start(tester);
      tracker.updateDisaster(null);
      expect(background.running, isFalse);
      tracker.updateDisaster('d2');
      await settle(tester);
      expect(background.running, isTrue);
      backend.checkedIn = true;
      tracker.recheck();
      await settle(tester);
      expect(background.running, isFalse);
      backend.checkedIn = false;
      tracker.recheck();
      await settle(tester);
      expect(background.running, isTrue);
      tracker.reset();
      expect(background.running, isFalse);
    });

    testWidgets('測位できないうちは常駐を始めない', (tester) async {
      location.failure = LocationProblem.denied;
      await start(tester);
      expect(background.starts, 0);
      await stop(tester);
    });

    testWidgets('常駐を始められなければ、画面を閉じたときに止める', (tester) async {
      background.canStart = false;
      await start(tester);
      tracker.setForeground(false);
      await next(tester);
      expect(backend.posts, hasLength(1));
    });

    testWidgets('開始の結果を待つ間に画面を閉じ、始められなくても止める', (tester) async {
      background
        ..canStart = false
        ..pending = Completer<void>();
      await start(tester);
      tracker.setForeground(false);
      background.pending!.complete();
      await settle(tester);
      await next(tester);
      expect(backend.posts, hasLength(1));
    });

    testWidgets('同意の説明で伝え、同意後に通知の許可を求める', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await start(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LocationSharingTile(tracker: tracker)),
        ),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.textContaining('画面を閉じている間も'), findsOneWidget);
      expect(find.textContaining('開いている間だけ'), findsNothing);
      expect(background.notificationRequests, 0);
      await tester.tap(find.text('同意して送信する'));
      await tester.pumpAndSettle();
      expect(background.notificationRequests, 1);
      expect(background.running, isTrue);
      await tracker.setConsent(false);
    });
  });

  group('同意の欄', () {
    Future<void> open(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LocationSharingTile(tracker: tracker)),
      ),
    );

    testWidgets('説明に同意したときだけ、許可を求めて送信を始める', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await start(tester);
      await open(tester);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(tracker.consented, isFalse);
      expect(location.permissionRequests, 0);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('同意して送信する'));
      await tester.pumpAndSettle();
      expect(tracker.consented, isTrue);
      expect(location.permissionRequests, 1);
      expect(backend.posts, hasLength(1));
      expect(find.text('約2分おきに送信しています'), findsOneWidget);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString(_consentKey), 'me');

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('OFF：現在地は送信しません'), findsOneWidget);
    });

    testWidgets('許可がなければ案内し、押したときだけ許可を求める', (tester) async {
      location.failure = LocationProblem.denied;
      await start(tester);
      await open(tester);
      await next(tester);
      expect(location.permissionRequests, 0);
      expect(find.text('位置情報が許可されていないため、送信できません'), findsOneWidget);
      location.failure = null;
      await tester.tap(find.text('位置情報を許可する'));
      await tester.pumpAndSettle();
      expect(location.permissionRequests, 1);
      expect(backend.posts, hasLength(1));
      await stop(tester);
    });

    testWidgets('災害がなく同意もしていなければ表示しない', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await start(tester, disaster: false);
      await open(tester);
      expect(find.byType(Switch), findsNothing);
    });
  });
}
