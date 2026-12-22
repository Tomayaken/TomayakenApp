import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tomayaken_app/models/shelter.dart';
import 'package:tomayaken_app/services/current_location_service.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_registration_service.dart';
import 'package:tomayaken_app/views/shelters/shelter_arrival_page.dart';

const _here = Shelter(id: 'here', name: '第一小学校', latitude: 0, longitude: 0);
const _shelterNames = {'here': '第一小学校', 'other': '中央公民館'};
final _now = DateTime(2026, 12, 22);

class _TokenStorage implements DeviceTokenStorage {
  @override
  Future<String?> read(String userId) async => 'device-token';
  @override
  Future<void> write(String userId, String token) async {}
}

class _AtShelter implements ArrivalLocationService {
  @override
  Future<Coordinates> locate() async =>
      Coordinates(0, 0, accuracyMeters: 10, timestamp: _now);
  @override
  // 静止中は通知が来ないだけで、監視は終わらない。
  Stream<Coordinates> watch() =>
      Stream.fromFuture(Completer<Coordinates>().future);
  @override
  Future<bool> openSettings(LocationProblem problem) async => false;
}

/// API仕様どおりに、チェックイン状態を持って応答するサーバー。
class _Backend {
  final names = {'me': '太郎', 'child': '花子'};

  /// 利用者ID → 滞在先の避難所ID。チェックインIDは `checkin-<利用者ID>`。
  final stays = <String, String>{};
  final posts = <String>[];
  final bodies = <Object?>[];

  /// この回数だけチェックインを受け付けたあと、[checkInError] を返す。
  int checkInsBeforeError = 0;
  String? checkInError;

  http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  http.Response _error(String code, [Object? details]) => _json(409, {
    'error': {'code': code, 'message': 'for developers', 'details': details},
  });

  Future<http.Response> handle(http.Request request) async {
    expect(request.headers['Authorization'], 'Bearer device-token');
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (request.method == 'GET') {
      expect(path, '/me/checkins');
      return _json(200, {
        'items': [
          for (final MapEntry(key: id, value: name) in names.entries)
            {
              'user': {'id': id, 'name': name},
              'checkin': stays[id] == null
                  ? null
                  : {
                      'id': 'checkin-$id',
                      'shelter': {
                        'id': stays[id],
                        'name': _shelterNames[stays[id]],
                      },
                    },
            },
        ],
      });
    }
    posts.add(path);
    if (path.startsWith('/checkins/')) {
      final id = path.split('/')[2].replaceFirst('checkin-', '');
      if (stays.remove(id) == null) return _error('NOT_CHECKED_IN');
      return _json(200, {'id': 'checkin-$id'});
    }
    expect(path, '/shelters/here/checkins');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    bodies.add(body);
    if (checkInError != null && checkInsBeforeError-- <= 0) {
      return _error(checkInError!);
    }
    final ids = (body['userIds'] as List).cast<String>();
    final conflicts = [
      for (final id in ids)
        if (stays[id] != null && stays[id] != 'here')
          {
            'userId': id,
            'checkinId': 'checkin-$id',
            'shelter': {'id': stays[id], 'name': _shelterNames[stays[id]]},
          },
    ];
    if (conflicts.isNotEmpty) {
      return _error('ALREADY_CHECKED_IN', {'conflicts': conflicts});
    }
    for (final id in ids) {
      stays[id] = 'here';
    }
    return _json(201, {'items': <Object>[]});
  }
}

void main() {
  late _Backend backend;
  final checkInButton = find.byKey(const ValueKey('check-in-button'));
  late int staysChanged;
  setUp(() {
    backend = _Backend();
    staysChanged = 0;
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ShelterArrivalPage(
          shelter: _here,
          locationService: _AtShelter(),
          now: () => _now,
          userId: 'me',
          onStaysChanged: () => staysChanged++,
          registrationService: UserRegistrationService(
            client: MockClient(backend.handle),
            baseUri: Uri.parse('https://example.com'),
            tokenStorage: _TokenStorage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool selected(WidgetTester tester, String name) =>
      tester
          .widget<CheckboxListTile>(
            find.ancestor(
              of: find.text(name),
              matching: find.byType(CheckboxListTile),
            ),
          )
          .value ??
      false;

  Future<void> tapCheckIn(WidgetTester tester) async {
    await tester.tap(checkInButton);
    // 移動の確認中は進捗バーが動き続けるため、pumpAndSettle では終わらない。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('世帯全員を選んだ状態で始まり、まとめてチェックイン・個別にチェックアウトできる', (tester) async {
    await open(tester);
    expect(selected(tester, '太郎'), isTrue);
    expect(selected(tester, '花子'), isTrue);
    expect(staysChanged, 0);

    await tapCheckIn(tester);
    expect(staysChanged, 1);
    expect(backend.bodies, [
      {
        'userIds': ['me', 'child'],
      },
    ]);
    expect(find.text('第一小学校に滞在中'), findsNWidgets(2));

    await tester.tap(find.text('チェックアウト').last);
    await tester.pumpAndSettle();
    expect(staysChanged, 2);
    expect(backend.posts.last, '/checkins/checkin-child/checkout');
    expect(find.text('第一小学校に滞在中'), findsOneWidget);
    expect(selected(tester, '花子'), isFalse);
  });

  testWidgets('選択を外した人は送らず、再読み込みしても選択を戻さない', (tester) async {
    await open(tester);
    await tester.tap(find.text('花子'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('滞在状態を再読み込み'));
    await tester.pumpAndSettle();
    expect(selected(tester, '花子'), isFalse);

    await tapCheckIn(tester);
    expect(backend.stays, {'me': 'here'});
  });

  testWidgets('別の避難所に滞在中なら確認し、承認後にチェックアウトしてからチェックインする', (tester) async {
    backend.stays['child'] = 'other';
    await open(tester);
    expect(find.text('中央公民館に滞在中'), findsOneWidget);

    await tapCheckIn(tester);
    expect(find.text('第一小学校へ移動しますか？'), findsOneWidget);
    expect(find.textContaining('花子さん：中央公民館に滞在中'), findsOneWidget);
    expect(backend.stays, {'child': 'other'});

    await tester.tap(find.text('移動する'));
    await tester.pumpAndSettle();
    expect(backend.posts, [
      '/shelters/here/checkins',
      '/checkins/checkin-child/checkout',
      '/shelters/here/checkins',
    ]);
    expect(backend.stays, {'me': 'here', 'child': 'here'});
    expect(find.text('第一小学校に滞在中'), findsNWidgets(2));
  });

  testWidgets('移動をキャンセルしたら誰の滞在状態も変えない', (tester) async {
    backend.stays['child'] = 'other';
    await open(tester);
    await tapCheckIn(tester);
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(backend.posts, ['/shelters/here/checkins']);
    expect(backend.stays, {'child': 'other'});
    expect(tester.widget<FilledButton>(checkInButton).onPressed, isNotNull);
  });

  testWidgets('確認中にほかの端末でチェックアウトされていても移動を続ける', (tester) async {
    backend.stays['child'] = 'other';
    await open(tester);
    await tapCheckIn(tester);
    backend.stays.remove('child');
    await tester.tap(find.text('移動する'));
    await tester.pumpAndSettle();
    expect(backend.stays, {'me': 'here', 'child': 'here'});
  });

  testWidgets('チェックアウト後のチェックインに失敗したら、途中であることを案内する', (tester) async {
    backend.stays['child'] = 'other';
    backend.checkInError = 'NO_ACTIVE_DISASTER';
    backend.checkInsBeforeError = 1;
    await open(tester);
    await tapCheckIn(tester);
    await tester.tap(find.text('移動する'));
    await tester.pumpAndSettle();
    expect(backend.stays, isEmpty);
    expect(find.textContaining('元の避難所はチェックアウトしましたが'), findsOneWidget);
    expect(selected(tester, '花子'), isTrue);
  });

  testWidgets('災害がなければ理由を案内し、サーバーのmessageは表示しない', (tester) async {
    backend.checkInError = 'NO_ACTIVE_DISASTER';
    await open(tester);
    await tapCheckIn(tester);
    expect(find.text('発生中の災害がないためチェックインできません。'), findsOneWidget);
    expect(find.textContaining('for developers'), findsNothing);
    expect(backend.stays, isEmpty);
  });

  test('競合の情報が欠けていれば、一部だけを移動の対象にしない', () {
    const valid = {
      'userId': 'me',
      'checkinId': 'c1',
      'shelter': {'id': 'other', 'name': '中央公民館'},
    };
    expect(
      const HouseholdException(
        'ALREADY_CHECKED_IN',
        details: {
          'conflicts': [valid],
        },
      ).checkInConflicts.single.shelterName,
      '中央公民館',
    );
    expect(
      const HouseholdException(
        'ALREADY_CHECKED_IN',
        details: {
          'conflicts': [
            valid,
            {'userId': 'child'},
          ],
        },
      ).checkInConflicts,
      isEmpty,
    );
  });
}
