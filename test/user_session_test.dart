import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tomayaken_app/services/device_token_storage.dart';
import 'package:tomayaken_app/services/user_identity_service.dart';
import 'package:tomayaken_app/services/user_session.dart';

class _MemoryDeviceTokenStorage implements DeviceTokenStorage {
  final Map<String, String> tokens = {};

  @override
  Future<String?> read(String userId) async => tokens[userId];

  @override
  Future<void> write(String userId, String token) async {
    tokens[userId] = token;
  }
}

Future<(UserSession, _MemoryDeviceTokenStorage)> _load({
  Map<String, Object> preferences = const {},
  Map<String, String> tokens = const {},
}) async {
  SharedPreferences.setMockInitialValues(preferences);
  final storage = _MemoryDeviceTokenStorage()..tokens.addAll(tokens);
  final identity = UserIdentityService(
    preferences: await SharedPreferences.getInstance(),
    tokenStorage: storage,
  );
  return (await UserSession.load(identity), storage);
}

void main() {
  test('端末トークンがなければ未登録', () async {
    final (session, _) = await _load();

    expect(session.isRegistered, isFalse);
    expect(session.userId, isNotEmpty);
  });

  test('保存したIDの端末トークンがあれば登録済み', () async {
    final (session, _) = await _load(
      preferences: {'user_id': 'saved-user'},
      tokens: {'saved-user': 'saved-token'},
    );

    expect(session.isRegistered, isTrue);
    expect(session.userId, 'saved-user');
  });

  test('利用者APIのクライアントは保存した端末トークンを付ける', () async {
    final (session, _) = await _load(
      preferences: {'user_id': 'saved-user'},
      tokens: {'saved-user': 'saved-token'},
    );
    late http.Request request;
    final client = session.client(
      inner: MockClient((received) async {
        request = received;
        return http.Response('{}', 200);
      }),
    );

    await client.get(Uri.parse('https://example.com/api/v1/me/household'));

    expect(request.headers['authorization'], 'Bearer saved-token');
  });

  test('401 が返ったら新しい利用者IDに切り替えて onExpired を呼ぶ', () async {
    final (session, _) = await _load(
      preferences: {'user_id': 'saved-user'},
      tokens: {'saved-user': 'revoked-token'},
    );
    var expired = 0;
    session.onExpired = () => expired++;
    final client = session.client(
      inner: MockClient((_) async => http.Response('{}', 401)),
    );

    await client.get(Uri.parse('https://example.com/api/v1/me/household'));
    await pumpEventQueue();

    expect(expired, 1);
    expect(session.isRegistered, isFalse);
    expect(session.userId, isNot('saved-user'));
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('user_id'), session.userId);
  });

  test('同時に 401 が返っても、切り替えは 1 回だけ', () async {
    final (session, _) = await _load(
      preferences: {'user_id': 'saved-user'},
      tokens: {'saved-user': 'revoked-token'},
    );
    var expired = 0;
    session.onExpired = () => expired++;

    await Future.wait([session.expire(), session.expire(), session.expire()]);

    expect(expired, 1);
  });

  test('未登録のときは expire しても何もしない', () async {
    final (session, _) = await _load();
    final before = session.userId;
    var expired = 0;
    session.onExpired = () => expired++;

    await session.expire();

    expect(expired, 0);
    expect(session.userId, before);
  });
}
