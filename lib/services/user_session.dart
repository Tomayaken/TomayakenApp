import 'package:http/http.dart' as http;

import 'authenticated_client.dart';
import 'user_identity_service.dart';

/// この端末の利用者（利用者IDと端末トークン）。
///
/// - 登録済みか（端末トークンを持っているか）で、起動したときの画面を決める。
/// - 利用者APIを呼ぶクライアント（[client]）を作る。
/// - サーバーが 401 を返してトークンが使えなくなったら、新しい利用者IDに切り替えて
///   [onExpired] を呼ぶ。アプリはそこで利用者登録の画面に戻す。
class UserSession {
  UserSession._(this._identity, this._userId, this._registered);

  /// 保存している利用者IDを読み、なければ作る。
  static Future<UserSession> load(UserIdentityService identity) async {
    final userId = await identity.getOrCreateUserId();
    final token = await identity.currentToken();
    return UserSession._(identity, userId, token != null);
  }

  final UserIdentityService _identity;
  String _userId;
  bool _registered;
  bool _expiring = false;

  /// トークンが使えなくなり、新しい利用者IDに切り替えたときに呼ぶ。
  void Function()? onExpired;

  /// 今の利用者ID。登録し直すと変わる。
  String get userId => _userId;

  /// 端末トークンを持っているか（利用者登録が済んでいるか）。
  bool get isRegistered => _registered;

  /// 利用者登録が済んだら呼ぶ（端末トークンは UserRegistrationService が保存する）。
  void markRegistered() => _registered = true;

  /// 利用者APIを呼ぶクライアント。端末トークンを付け、401 なら [expire] する。
  http.Client client({http.Client? inner}) => AuthenticatedClient(
    tokenProvider: _identity.currentToken,
    onUnauthorized: expire,
    inner: inner,
  );

  /// 端末トークンが使えなくなったときに、新しい利用者IDに切り替える。
  ///
  /// 同時に返った複数の 401 で、何度も切り替えないようにする。
  Future<void> expire() async {
    if (_expiring || !_registered) return;
    _expiring = true;
    try {
      _userId = await _identity.resetUserId();
      _registered = false;
      onExpired?.call();
    } finally {
      _expiring = false;
    }
  }
}
