import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 画面を閉じている間も、アプリの処理を続けるための OS の機能。
abstract interface class BackgroundExecution {
  /// この端末で使えるか。使えなければ、送信はアプリの表示中だけになる。
  bool get isSupported;

  /// 通知の許可を求める。拒否されても [start] はできる（通知が見えないだけ）。
  Future<void> requestNotificationPermission();

  /// アプリの表示中に呼ぶ。始められなければ false。
  Future<bool> start();
  Future<void> stop();
}

/// Android のフォアグラウンドサービス（`LocationSharingService.kt`）を使う。
/// iOS などは未対応。
class DeviceBackgroundExecution implements BackgroundExecution {
  const DeviceBackgroundExecution();

  static const _channel = MethodChannel('tomayaken/location_sharing');

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> requestNotificationPermission() =>
      _invoke('requestNotificationPermission');

  @override
  Future<bool> start() async => await _invoke('start') ?? false;

  @override
  Future<void> stop() => _invoke('stop');

  Future<bool?> _invoke(String method) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<bool>(method);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
