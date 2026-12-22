import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/models/shelter.dart';
import 'package:tomayaken_app/services/current_location_service.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';
import 'package:tomayaken_app/views/shelters/shelter_arrival_page.dart';

class _Location implements ArrivalLocationService {
  late final StreamController<Coordinates> updates;
  late Coordinates current;
  Completer<Coordinates>? pending;
  LocationProblem? failure;
  int cancellations = 0;
  int requests = 0;

  _Location() {
    updates = StreamController<Coordinates>.broadcast(
      onCancel: () => cancellations++,
    );
  }
  @override
  Future<Coordinates> locate() async {
    requests++;
    if (failure != null) throw LocationFailure(failure!);
    return pending == null ? current : await pending!.future;
  }

  @override
  Stream<Coordinates> watch() => updates.stream;
  @override
  Future<bool> openSettings(LocationProblem problem) async => false;
}

const shelter = Shelter(
  id: 'target',
  latitude: 0,
  longitude: 0,
  name: '対象避難所',
  distanceMeters: 1,
  capacity: 100,
  currentOccupancy: 120,
  isOverCapacity: true,
);

void main() {
  late _Location location;
  late DateTime now;
  late int actions;
  final button = find.byKey(const ValueKey('check-in-button'));
  final metersPerDegree = Geolocator.distanceBetween(0, 0, 1, 0);
  Coordinates fix(double meters, {double accuracy = 10, DateTime? time}) =>
      Coordinates(
        meters / metersPerDegree,
        0,
        accuracyMeters: accuracy,
        timestamp: time ?? now,
      );
  setUp(() {
    now = DateTime(2026, 11, 24);
    location = _Location();
    location.current = fix(200);
    actions = 0;
  });

  Future<void> open(
    WidgetTester tester, {
    bool connectAction = true,
    UserRegistrationService? service,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await location.updates.close();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: ShelterArrivalPage(
          shelter: shelter,
          locationService: location,
          now: () => now,
          registrationService: service,
          userId: service == null ? null : 'member',
          onCheckIn: connectAction
              ? (selected) async {
                  expect(selected.id, 'target');
                  actions++;
                }
              : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester) =>
      tester.widget<FilledButton>(button).onPressed != null;

  testWidgets('移動を承認した場合だけチェックアウトして再登録する', (tester) async {
    location.current = fix(0);
    FlutterSecureStorage.setMockInitialValues({'device_token_member': 'token'});
    final writes = <String>[];
    const source = {'id': 'source', 'name': '出発元'};
    Map<String, String>? current = source;
    final service = UserRegistrationService(
      baseUri: Uri.parse('https://example.com'),
      client: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'user': {'id': 'member', 'name': 'Member'},
                  'checkin': current == null
                      ? null
                      : {'id': 'stay', 'shelter': current},
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        writes.add(path);
        if (path.endsWith('/checkout')) {
          current = null;
        } else {
          expect(jsonDecode(request.body), {
            'userIds': ['member'],
          });
          if (current == source) {
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'ALREADY_CHECKED_IN',
                  'details': {
                    'conflicts': [
                      {
                        'userId': 'member',
                        'checkinId': 'stay',
                        'shelter': source,
                      },
                    ],
                  },
                },
              }),
              409,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          current = {'id': shelter.id, 'name': shelter.name};
        }
        return http.Response('{}', 200);
      }),
    );
    await open(tester, service: service);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    const checkInPath = '/api/v1/shelters/target/checkins';
    expect(writes, [checkInPath]);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('移動する'));
    await tester.pumpAndSettle();
    expect(writes, [
      checkInPath,
      checkInPath,
      '/api/v1/checkins/stay/checkout',
      checkInPath,
    ]);
    expect(find.text('${shelter.name}に滞在中'), findsOneWidget);
    expect(enabled(tester), isFalse);
  });

  testWidgets('一覧の古い距離を使わず、圏外→圏内→圏外でボタンを切り替える', (tester) async {
    await open(tester);
    expect(enabled(tester), isFalse);
    expect(find.textContaining('チェックイン可能範囲まであと'), findsOneWidget);
    await tester.tap(button);
    expect(actions, 0);
    location.updates.add(fix(50));
    await tester.pumpAndSettle();
    expect(enabled(tester), isTrue);
    location.updates.add(fix(150));
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    expect(actions, 0);
  });

  testWidgets('押下時の位置が圏外なら処理を呼ばない', (tester) async {
    location.current = fix(50);
    await open(tester);
    expect(enabled(tester), isTrue);
    location.current = fix(150);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(actions, 0);
    expect(enabled(tester), isFalse);
    expect(location.requests, 2);
  });

  testWidgets('圏内を再確認した場合だけ処理を一度呼ぶ。満員でも距離判定はできる', (tester) async {
    location.current = fix(50);
    await open(tester);
    location.pending = Completer<Coordinates>();
    await tester.tap(button);
    await tester.pump();
    expect(enabled(tester), isFalse);
    await tester.tap(button);
    location.pending!.complete(fix(50));
    await tester.pumpAndSettle();
    expect(actions, 1);
    expect(location.requests, 2);
  });

  testWidgets('確認処理の古い圏内位置より、新しいストリームの圏外位置を優先する', (tester) async {
    location.current = fix(50);
    await open(tester);
    location.pending = Completer<Coordinates>();
    await tester.tap(button);
    await tester.pump();
    location.updates.add(fix(150, time: now.add(const Duration(seconds: 1))));
    await tester.pump();
    location.pending!.complete(fix(50));
    await tester.pumpAndSettle();
    expect(actions, 0);
    expect(enabled(tester), isFalse);
  });

  testWidgets('精度不足・古い位置は無効になり、正しい位置の更新で回復する', (tester) async {
    location.current = fix(50, accuracy: 100);
    await open(tester);
    expect(enabled(tester), isFalse);
    expect(find.textContaining('精度が不十分'), findsOneWidget);
    location.updates.add(fix(50));
    await tester.pumpAndSettle();
    expect(enabled(tester), isTrue);
    now = now.add(const Duration(seconds: 31));
    await tester.pump(const Duration(seconds: 1));
    expect(enabled(tester), isFalse);
    expect(find.textContaining('位置情報が古くなりました'), findsOneWidget);
    location.updates.add(fix(50));
    await tester.pumpAndSettle();
    expect(enabled(tester), isTrue);
  });

  testWidgets('静止して監視通知がなくても定期測位でチェックインできる', (tester) async {
    location.current = fix(0);
    await open(tester);
    for (var i = 0; i < 3; i++) {
      now = now.add(const Duration(seconds: 15));
      location.current = fix(0);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
    }
    expect(location.requests, 4);
    expect(enabled(tester), isTrue);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(actions, 1);
  });

  testWidgets('定期測位でも古い結果や圏外の位置ではチェックインを許可しない', (tester) async {
    location.current = fix(0);
    await open(tester);
    now = now.add(const Duration(seconds: 31));
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    location.current = fix(200);
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    expect(find.textContaining('チェックイン可能範囲まであと'), findsOneWidget);
    expect(actions, 0);
  });

  testWidgets('定期測位の結果が画面の背景移行後に届いても無視する', (tester) async {
    location.current = fix(0);
    await open(tester);
    location.pending = Completer<Coordinates>();
    await tester.pump(const Duration(seconds: 15));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.scheduleForcedFrame();
    await tester.pump();
    location.pending!.complete(fix(0));
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    expect(actions, 0);
  });

  testWidgets('監視エラーでは無効にし、再取得で監視を再開できる', (tester) async {
    location.current = fix(50);
    await open(tester);
    location.updates.addError(const LocationFailure(LocationProblem.disabled));
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    expect(location.cancellations, 1);
    await tester.tap(find.text('現在地を再取得'));
    await tester.pumpAndSettle();
    expect(enabled(tester), isTrue);
  });

  testWidgets('最初の権限拒否・取得失敗時も押せない', (tester) async {
    location.failure = LocationProblem.denied;
    await open(tester);
    expect(enabled(tester), isFalse);
    expect(location.updates.hasListener, isFalse);
    expect(find.textContaining('位置情報を許可し'), findsOneWidget);
  });

  testWidgets('背景移行で監視を止め、確認途中の結果も破棄する', (tester) async {
    location.current = fix(50);
    await open(tester);
    location.pending = Completer<Coordinates>();
    await tester.tap(button);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(enabled(tester), isFalse);
    expect(location.cancellations, 1);
    final pending = location.pending!;
    location.pending = null;
    pending.complete(fix(50));
    await tester.pump();
    expect(actions, 0);
    location.current = fix(150);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    expect(location.updates.hasListener, isTrue);
  });

  testWidgets('画面破棄で位置情報の監視を停止する', (tester) async {
    await open(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(location.cancellations, 1);
    expect(location.updates.hasListener, isFalse);
    await tester.pump(const Duration(minutes: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('登録処理未接続なら登録済みと誤認させない案内を表示する', (tester) async {
    location.current = fix(50);
    await open(tester, connectAction: false);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('到着を確認しました'), findsOneWidget);
    expect(find.textContaining('チェックイン登録はまだ行われていません'), findsOneWidget);
  });
}
